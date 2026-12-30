// Package klv builds the numbered test packets. The source sends them and the verifier builds
// them again from the number, to compare byte for byte.
package klv

import "encoding/binary"

// key is the MISB ST 0601 universal key.
var key = []byte{0x06, 0x0e, 0x2b, 0x34, 0x02, 0x0b, 0x01, 0x01, 0x0e, 0x01, 0x03, 0x01, 0x01, 0x00, 0x00, 0x00}

const valueLen = 96

// Packet returns the packet with sequence number seq.
func Packet(seq uint32) []byte {
	p := append([]byte(nil), key...)
	p = append(p, valueLen)
	v := make([]byte, valueLen)
	binary.BigEndian.PutUint32(v, seq)
	for i := 4; i < valueLen; i++ {
		v[i] = byte(int(seq)*31 + i)
	}
	return append(p, v...)
}

// Seq returns the sequence number of p, and false if p is not a packet made by Packet.
func Seq(p []byte) (uint32, bool) {
	start := len(key) + 1
	if len(p) != start+valueLen {
		return 0, false
	}
	seq := binary.BigEndian.Uint32(p[start:])
	return seq, string(p) == string(Packet(seq))
}
