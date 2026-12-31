// Command shaper is a UDP forwarder that makes the uplink worse: it limits the rate, delays and
// drops packets from the clients to the destination. The way back is not touched.
package main

import (
	"flag"
	"log"
	"math/rand"
	"net"
	"sync"
	"time"
)

type packet struct {
	due  time.Time
	data []byte
}

type client struct {
	queue chan packet
	free  time.Time // when the limited link has sent everything queued so far
}

func main() {
	listen := flag.String("listen", ":8891", "listen address")
	dest := flag.String("dest", "127.0.0.1:8890", "destination")
	rate := flag.Float64("mbit", 2, "uplink rate in Mbit/s")
	delay := flag.Duration("delay", 100*time.Millisecond, "one way uplink delay")
	loss := flag.Float64("loss", 0.02, "fraction of uplink packets dropped")
	maxQueue := flag.Duration("queue", 500*time.Millisecond, "longest wait for the link before a packet is dropped")
	flag.Parse()

	la, err := net.ResolveUDPAddr("udp", *listen)
	if err != nil {
		log.Fatal(err)
	}
	da, err := net.ResolveUDPAddr("udp", *dest)
	if err != nil {
		log.Fatal(err)
	}
	in, err := net.ListenUDP("udp", la)
	if err != nil {
		log.Fatal(err)
	}

	var mu sync.Mutex
	clients := map[string]*client{}
	var received, lost, overflow int
	go func() {
		for range time.Tick(30 * time.Second) {
			mu.Lock()
			log.Printf("received %d, lost %d, queue full %d", received, lost, overflow)
			mu.Unlock()
		}
	}()

	buf := make([]byte, 2048)
	for {
		n, addr, err := in.ReadFromUDP(buf)
		if err != nil {
			log.Fatal(err)
		}
		mu.Lock()
		received++
		c := clients[addr.String()]
		if c == nil {
			out, err := net.DialUDP("udp", nil, da)
			if err != nil {
				log.Fatal(err)
			}
			c = &client{queue: make(chan packet, 8192)}
			clients[addr.String()] = c
			go func() { // uplink, in order
				for p := range c.queue {
					time.Sleep(time.Until(p.due))
					_, _ = out.Write(p.data)
				}
			}()
			go func(addr *net.UDPAddr) { // way back
				back := make([]byte, 2048)
				for {
					n, err := out.Read(back)
					if err != nil {
						time.Sleep(100 * time.Millisecond)
						continue
					}
					_, _ = in.WriteToUDP(back[:n], addr)
				}
			}(addr)
		}
		now := time.Now()
		if c.free.Before(now) {
			c.free = now
		}
		switch {
		case c.free.Sub(now) > *maxQueue:
			overflow++
		default:
			// 28 bytes of IP and UDP headers
			c.free = c.free.Add(time.Duration(float64((n+28)*8) / (*rate * 1e6) * float64(time.Second)))
			if rand.Float64() < *loss { // lost after it used the link
				lost++
			} else {
				select {
				case c.queue <- packet{due: c.free.Add(*delay), data: append([]byte(nil), buf[:n]...)}:
				default:
					overflow++
				}
			}
		}
		mu.Unlock()
	}
}
