// Package relay pulls MPEG-TS over RTSP and sends the transport stream on over SRT, without
// demultiplexing it, so that KLV tracks arrive as the source wrote them.
//
// The exported functions only use types that gomobile can bind.
package relay

import (
	"context"
	"encoding/json"
	"errors"
	"sync"
	"time"

	"github.com/bluenviron/gortsplib/v5"
	"github.com/bluenviron/gortsplib/v5/pkg/base"
	"github.com/bluenviron/gortsplib/v5/pkg/format"
	srt "github.com/datarhei/gosrt"
	"github.com/pion/rtp"
)

const (
	srtPayload = 1316            // seven TS packets
	srtLatency = 1 * time.Second // fixed by the pass/fail criteria
	queueLen   = 4096            // about 5 MB, 25 s at 1.5 Mbit/s
)

type status struct {
	Running       bool   `json:"running"`
	RTSP          string `json:"rtsp"`
	SRT           string `json:"srt"`
	RTSPConnects  int    `json:"rtspConnects"`
	SRTConnects   int    `json:"srtConnects"`
	BytesIn       int64  `json:"bytesIn"`
	BytesOut      int64  `json:"bytesOut"`
	Dropped       int64  `json:"droppedChunks"`
	Retransmitted uint64 `json:"srtRetransmitted"`
	SendDropped   uint64 `json:"srtSendDropped"`
	Error         string `json:"error"`
}

var (
	mu     sync.Mutex
	st     = status{RTSP: "idle", SRT: "idle"}
	cancel context.CancelFunc
	done   sync.WaitGroup
)

// Start relays rtspURL to srtURL until Stop is called. Both sides reconnect by themselves.
func Start(rtspURL string, srtURL string) error {
	u, err := base.ParseURL(rtspURL)
	if err != nil {
		return err
	}

	config := srt.DefaultConfig()
	address, err := config.UnmarshalURL(srtURL)
	if err != nil {
		return err
	}
	config.Latency = srtLatency
	config.PeerLatency = srtLatency
	config.ReceiverLatency = srtLatency
	if err := config.Validate(); err != nil {
		return err
	}

	mu.Lock()
	defer mu.Unlock()
	if cancel != nil {
		return errors.New("already running")
	}

	ctx, c := context.WithCancel(context.Background())
	cancel = c
	st = status{Running: true, RTSP: "connecting", SRT: "connecting"}

	queue := make(chan []byte, queueLen)
	done.Add(2)
	go readLoop(ctx, u, queue)
	go sendLoop(ctx, address, config, queue)

	return nil
}

// Stop ends the relay and waits for both connections to close.
func Stop() {
	mu.Lock()
	c := cancel
	cancel = nil
	mu.Unlock()

	if c == nil {
		return
	}
	c()
	done.Wait()

	update(func() { st.Running, st.RTSP, st.SRT = false, "idle", "idle" })
}

// Status returns the current state and counters as JSON.
func Status() string {
	mu.Lock()
	defer mu.Unlock()
	b, err := json.Marshal(st)
	if err != nil {
		return "{}"
	}
	return string(b)
}

func update(f func()) {
	mu.Lock()
	defer mu.Unlock()
	f()
}

func pause(ctx context.Context) {
	select {
	case <-ctx.Done():
	case <-time.After(time.Second):
	}
}

func readLoop(ctx context.Context, u *base.URL, queue chan<- []byte) {
	defer done.Done()

	for ctx.Err() == nil {
		err := read(ctx, u, queue)
		if ctx.Err() != nil {
			return
		}
		update(func() { st.RTSP, st.Error = "reconnecting", "rtsp: "+err.Error() })
		pause(ctx)
	}
}

func read(ctx context.Context, u *base.URL, queue chan<- []byte) error {
	protocol := gortsplib.ProtocolTCP
	client := &gortsplib.Client{Scheme: u.Scheme, Host: u.Host, Protocol: &protocol}
	if err := client.Start(); err != nil {
		return err
	}

	stop := context.AfterFunc(ctx, client.Close)
	defer func() {
		if stop() {
			client.Close()
		}
	}()

	desc, _, err := client.Describe(u)
	if err != nil {
		return err
	}

	var forma *format.MPEGTS
	media := desc.FindFormat(&forma)
	if media == nil {
		return errors.New("the source does not send MPEG-TS over RTSP")
	}
	if _, err := client.Setup(desc.BaseURL, media, 0, 0); err != nil {
		return err
	}

	client.OnPacketRTP(media, forma, func(pkt *rtp.Packet) {
		data := pkt.Payload
		update(func() { st.BytesIn += int64(len(data)) })
		for len(data) > 0 {
			n := min(len(data), srtPayload)
			chunk := append([]byte(nil), data[:n]...)
			data = data[n:]
			select {
			case queue <- chunk:
			default:
				update(func() { st.Dropped++ })
			}
		}
	})

	if _, err := client.Play(nil); err != nil {
		return err
	}
	update(func() { st.RTSP = "playing"; st.RTSPConnects++ })

	return client.Wait()
}

func sendLoop(ctx context.Context, address string, config srt.Config, queue <-chan []byte) {
	defer done.Done()

	for ctx.Err() == nil {
		conn, err := srt.DialWithContext(ctx, "srt", address, config)
		if err != nil {
			if ctx.Err() != nil {
				return
			}
			update(func() { st.SRT, st.Error = "reconnecting", "srt: "+err.Error() })
			pause(ctx)
			continue
		}
		update(func() { st.SRT = "connected"; st.SRTConnects++ })

		err = send(ctx, conn, queue)
		_ = conn.Close()
		if ctx.Err() != nil {
			return
		}
		update(func() { st.SRT, st.Error = "reconnecting", "srt: "+err.Error() })
		pause(ctx)
	}
}

func send(ctx context.Context, conn srt.Conn, queue <-chan []byte) error {
	var stats srt.Statistics
	var baseRetrans, baseDrop uint64
	update(func() { baseRetrans, baseDrop = st.Retransmitted, st.SendDropped })

	tick := time.NewTicker(time.Second)
	defer tick.Stop()

	for {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-tick.C:
			conn.Stats(&stats)
			update(func() {
				st.Retransmitted = baseRetrans + stats.Accumulated.PktRetrans
				st.SendDropped = baseDrop + stats.Accumulated.PktSendDrop
			})
		case chunk := <-queue:
			if _, err := conn.Write(chunk); err != nil {
				return err
			}
			update(func() { st.BytesOut += int64(len(chunk)) })
		}
	}
}
