// Command relay-cli runs the relay on a computer, to test it without a phone.
package main

import (
	"flag"
	"log"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/TAK-NZ/feasibility-studies/video-relay-on-phone/relay"
)

func main() {
	rtsp := flag.String("rtsp", "", "RTSP source URL")
	srt := flag.String("srt", "", "SRT destination URL")
	flag.Parse()

	if err := relay.Start(*rtsp, *srt); err != nil {
		log.Fatal(err)
	}

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, os.Interrupt, syscall.SIGTERM)
	for {
		select {
		case <-sig:
			relay.Stop()
			log.Print(relay.Status())
			return
		case <-time.After(10 * time.Second):
			log.Print(relay.Status())
		}
	}
}
