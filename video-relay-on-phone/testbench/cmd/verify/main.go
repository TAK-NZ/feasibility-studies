// Command verify reads the stream back from the media server and writes one JSON line per
// publisher session, and a progress line every 10 seconds.
package main

import (
	"encoding/json"
	"flag"
	"log"
	"os"
	"sync"
	"time"

	"github.com/bluenviron/gortsplib/v5"
	"github.com/bluenviron/gortsplib/v5/pkg/base"
	"github.com/bluenviron/gortsplib/v5/pkg/format"
	"github.com/pion/rtp"

	"testbench/klv"
)

type session struct {
	Kind      string    `json:"kind"`
	Start     time.Time `json:"start"`
	Last      time.Time `json:"last"`
	KLV       int       `json:"klv"`
	FirstSeq  uint32    `json:"firstSeq"`
	LastSeq   uint32    `json:"lastSeq"`
	BadKLV    int       `json:"badKlv"`
	Frames    int       `json:"frames"`
	Gaps      []gap     `json:"gaps,omitempty"` // silences over a second
}

type gap struct {
	End time.Time `json:"end"`
	Sec float64   `json:"sec"`
}

func main() {
	url := flag.String("url", "", "RTSP URL to read from the media server")
	flag.Parse()

	u, err := base.ParseURL(*url)
	if err != nil {
		log.Fatal(err)
	}
	out := json.NewEncoder(os.Stdout)

	for {
		read(u, out)
		time.Sleep(200 * time.Millisecond)
	}
}

func read(u *base.URL, out *json.Encoder) {
	protocol := gortsplib.ProtocolTCP
	c := &gortsplib.Client{Scheme: u.Scheme, Host: u.Host, Protocol: &protocol, ReadTimeout: 20 * time.Second}
	if c.Start() != nil {
		return
	}
	defer c.Close()

	desc, _, err := c.Describe(u)
	if err != nil {
		return // nobody is publishing
	}
	var h264f *format.H264
	var klvf *format.KLV
	vm, km := desc.FindFormat(&h264f), desc.FindFormat(&klvf)
	if vm == nil || km == nil {
		_ = out.Encode(map[string]any{"kind": "missing-track", "time": time.Now(), "video": vm != nil, "klv": km != nil})
		time.Sleep(5 * time.Second)
		return
	}
	vd, err := h264f.CreateDecoder()
	if err != nil {
		log.Fatal(err)
	}
	kd, err := klvf.CreateDecoder()
	if err != nil {
		log.Fatal(err)
	}
	if err := c.SetupAll(desc.BaseURL, desc.Medias); err != nil {
		return
	}

	var mu sync.Mutex
	s := session{Kind: "progress"}
	arrived := func() {
		now := time.Now()
		if s.Start.IsZero() {
			s.Start = now
		} else if sec := now.Sub(s.Last).Seconds(); sec > 1 {
			s.Gaps = append(s.Gaps, gap{End: now, Sec: sec})
		}
		s.Last = now
	}

	c.OnPacketRTP(vm, h264f, func(pkt *rtp.Packet) {
		if _, err := vd.Decode(pkt); err != nil {
			return
		}
		mu.Lock()
		defer mu.Unlock()
		arrived()
		s.Frames++
	})
	c.OnPacketRTP(km, klvf, func(pkt *rtp.Packet) {
		unit, err := kd.Decode(pkt)
		if err != nil {
			return
		}
		mu.Lock()
		defer mu.Unlock()
		arrived()
		seq, ok := klv.Seq(unit)
		if !ok {
			s.BadKLV++
			return
		}
		if s.KLV == 0 {
			s.FirstSeq = seq
		}
		s.LastSeq = seq
		s.KLV++
	})

	if _, err := c.Play(nil); err != nil {
		return
	}

	finished := make(chan struct{})
	go func() {
		_ = c.Wait()
		close(finished)
	}()
	for {
		select {
		case <-finished:
			mu.Lock()
			s.Kind = "session"
			_ = out.Encode(s)
			mu.Unlock()
			return
		case <-time.After(10 * time.Second):
			mu.Lock()
			_ = out.Encode(s)
			mu.Unlock()
		}
	}
}
