// Command source stands in for the drone controller. It serves H.264 and numbered KLV packets
// as MPEG-TS over RTSP.
package main

import (
	"bufio"
	"flag"
	"log"
	"os"
	"sync"
	"time"

	"github.com/bluenviron/gortsplib/v5"
	"github.com/bluenviron/gortsplib/v5/pkg/base"
	"github.com/bluenviron/gortsplib/v5/pkg/description"
	"github.com/bluenviron/gortsplib/v5/pkg/format"
	"github.com/bluenviron/gortsplib/v5/pkg/liberrors"
	"github.com/bluenviron/mediacommon/v2/pkg/codecs/h264"
	"github.com/bluenviron/mediacommon/v2/pkg/formats/mpegts"
	"github.com/bluenviron/mediacommon/v2/pkg/formats/mpegts/codecs"
	"github.com/pion/rtp"

	"testbench/klv"
)

const fps = 30

type handler struct {
	user, pass string
	mutex      sync.RWMutex
	stream     *gortsplib.ServerStream
}

func (h *handler) check(conn *gortsplib.ServerConn, req *base.Request) (*base.Response, *gortsplib.ServerStream, error) {
	if h.user != "" && !conn.VerifyCredentials(req, h.user, h.pass) {
		return &base.Response{StatusCode: base.StatusUnauthorized}, nil, liberrors.ErrServerAuth{}
	}
	h.mutex.RLock()
	defer h.mutex.RUnlock()
	return &base.Response{StatusCode: base.StatusOK}, h.stream, nil
}

func (h *handler) OnDescribe(ctx *gortsplib.ServerHandlerOnDescribeCtx) (*base.Response, *gortsplib.ServerStream, error) {
	return h.check(ctx.Conn, ctx.Request)
}

func (h *handler) OnSetup(ctx *gortsplib.ServerHandlerOnSetupCtx) (*base.Response, *gortsplib.ServerStream, error) {
	return h.check(ctx.Conn, ctx.Request)
}

func (h *handler) OnPlay(*gortsplib.ServerHandlerOnPlayCtx) (*base.Response, error) {
	log.Print("reader playing")
	return &base.Response{StatusCode: base.StatusOK}, nil
}

// accessUnits splits an Annex B file into access units, using the access unit delimiters.
func accessUnits(path string) [][][]byte {
	raw, err := os.ReadFile(path)
	if err != nil {
		log.Fatal(err)
	}
	var starts []int
	for i := 0; i+4 < len(raw); i++ {
		if raw[i] == 0 && raw[i+1] == 0 && raw[i+2] == 0 && raw[i+3] == 1 && raw[i+4]&0x1f == 9 {
			starts = append(starts, i)
		}
	}
	var out [][][]byte
	for i, s := range starts {
		end := len(raw)
		if i+1 < len(starts) {
			end = starts[i+1]
		}
		var au h264.AnnexB
		if err := au.Unmarshal(raw[s:end]); err != nil {
			log.Fatal(err)
		}
		out = append(out, au)
	}
	if len(out) == 0 {
		log.Fatal("no access unit delimiters in ", path)
	}
	return out
}

// packetizer collects TS packets and sends them in RTP packets of seven.
type packetizer struct {
	stream *gortsplib.ServerStream
	media  *description.Media
	buf    []byte
	seq    uint16
	ts     uint32
}

func (p *packetizer) Write(b []byte) (int, error) {
	p.buf = append(p.buf, b...)
	for len(p.buf) >= 1316 {
		pkt := &rtp.Packet{
			Header:  rtp.Header{Version: 2, PayloadType: 33, SequenceNumber: p.seq, Timestamp: p.ts, SSRC: 0x54414b},
			Payload: append([]byte(nil), p.buf[:1316]...),
		}
		p.seq++
		p.buf = p.buf[1316:]
		if err := p.stream.WritePacketRTP(p.media, pkt); err != nil {
			log.Print(err)
		}
	}
	return len(b), nil
}

func main() {
	address := flag.String("address", ":8554", "listen address")
	video := flag.String("video", "video.h264", "Annex B H.264 file at 30 frames/s, with access unit delimiters")
	user := flag.String("user", "", "read user")
	pass := flag.String("pass", "", "read password")
	flag.Parse()

	aus := accessUnits(*video)

	h := &handler{user: *user, pass: *pass}
	h.mutex.Lock()
	server := &gortsplib.Server{Handler: h, RTSPAddress: *address}
	if err := server.Start(); err != nil {
		log.Fatal(err)
	}
	media := &description.Media{Type: description.MediaTypeVideo, Formats: []format.Format{&format.MPEGTS{}}}
	h.stream = &gortsplib.ServerStream{Server: server, Desc: &description.Session{Medias: []*description.Media{media}}}
	if err := h.stream.Initialize(); err != nil {
		log.Fatal(err)
	}
	h.mutex.Unlock()

	pk := &packetizer{stream: h.stream, media: media}
	out := bufio.NewWriterSize(pk, 188)
	videoTrack := &mpegts.Track{Codec: &codecs.H264{}}
	klvTrack := &mpegts.Track{Codec: &codecs.KLV{Synchronous: false}}
	writer := &mpegts.Writer{W: out, Tracks: []*mpegts.Track{videoTrack, klvTrack}}
	if err := writer.Initialize(); err != nil {
		log.Fatal(err)
	}

	log.Printf("serving %d frames in a loop on %s", len(aus), *address)

	start := time.Now()
	var seq uint32
	for n := 0; ; n++ {
		time.Sleep(time.Until(start.Add(time.Duration(n) * time.Second / fps)))
		pts := int64(n) * 90000 / fps
		pk.ts = uint32(pts)
		if err := writer.WriteH264(videoTrack, pts, pts, aus[n%len(aus)]); err != nil {
			log.Fatal(err)
		}
		if n%3 == 0 { // 10 packets/s
			if err := writer.WriteKLV(klvTrack, pts, klv.Packet(seq)); err != nil {
				log.Fatal(err)
			}
			seq++
		}
		if err := out.Flush(); err != nil {
			log.Fatal(err)
		}
	}
}
