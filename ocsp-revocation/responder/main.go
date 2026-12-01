// Command responder is the study prototype of an OCSP responder for the tak-infra PKI: it answers from the
// `openssl ca` index files that revoke-cert.sh already keeps (one per Enrollment CA) and signs with the Enrollment
// CA key in AWS KMS (kms:Sign on a digest), so no key leaves KMS. It is not production code.
package main

import (
	"bufio"
	"context"
	"crypto"
	"crypto/rsa"
	"crypto/sha1"
	"crypto/sha256"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/asn1"
	"encoding/base64"
	"encoding/pem"
	"flag"
	"fmt"
	"io"
	"log"
	"math/big"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/aws/aws-sdk-go-v2/config"
	"github.com/aws/aws-sdk-go-v2/service/kms"
	"github.com/aws/aws-sdk-go-v2/service/kms/types"
	"golang.org/x/crypto/ocsp"
)

type revocation struct {
	at     time.Time
	reason int
}

// authority is one Enrollment CA: its certificate, its signer and its index file.
type authority struct {
	cert      *x509.Certificate
	signer    crypto.Signer
	indexPath string
	mu        sync.Mutex
	mtime     time.Time
	size      int64
	revoked   map[string]revocation
}

var reasons = map[string]int{"unspecified": 0, "keyCompromise": 1, "CACompromise": 2, "affiliationChanged": 3, "superseded": 4, "cessationOfOperation": 5, "certificateHold": 6}

// load re-reads the index when its modification time or size changed.
func (a *authority) load() (map[string]revocation, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	st, err := os.Stat(a.indexPath)
	if err != nil {
		return nil, err
	}
	if a.revoked != nil && st.ModTime().Equal(a.mtime) && st.Size() == a.size {
		return a.revoked, nil
	}
	f, err := os.Open(a.indexPath)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	m := map[string]revocation{}
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		p := strings.Split(sc.Text(), "\t")
		if len(p) < 4 || p[0] != "R" {
			continue
		}
		rev := strings.SplitN(p[2], ",", 2)
		t, err := time.Parse("060102150405Z", rev[0])
		if err != nil {
			continue
		}
		r := revocation{at: t}
		if len(rev) == 2 {
			r.reason = reasons[rev[1]]
		}
		n, ok := new(big.Int).SetString(p[3], 16)
		if !ok {
			continue
		}
		m[n.String()] = r
	}
	a.revoked, a.mtime, a.size = m, st.ModTime(), st.Size()
	return m, nil
}

func hashOf(h crypto.Hash, b []byte) []byte {
	switch h {
	case crypto.SHA1:
		s := sha1.Sum(b)
		return s[:]
	case crypto.SHA256:
		s := sha256.Sum256(b)
		return s[:]
	}
	return nil
}

// matches reports whether the request names this CA as issuer.
func (a *authority) matches(req *ocsp.Request) bool {
	var spki struct {
		Algorithm pkix.AlgorithmIdentifier
		PublicKey asn1.BitString
	}
	if _, err := asn1.Unmarshal(a.cert.RawSubjectPublicKeyInfo, &spki); err != nil {
		return false
	}
	nh, kh := hashOf(req.HashAlgorithm, a.cert.RawSubject), hashOf(req.HashAlgorithm, spki.PublicKey.RightAlign())
	return nh != nil && string(nh) == string(req.IssuerNameHash) && string(kh) == string(req.IssuerKeyHash)
}

type server struct {
	cas      []*authority
	validity time.Duration
}

func (s *server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	t0 := time.Now()
	var der []byte
	var err error
	switch r.Method {
	case http.MethodPost:
		der, err = io.ReadAll(io.LimitReader(r.Body, 1<<16))
	case http.MethodGet:
		der, err = base64.StdEncoding.DecodeString(strings.TrimPrefix(r.URL.Path, "/"))
	default:
		http.Error(w, "method", http.StatusMethodNotAllowed)
		return
	}
	req, perr := ocsp.ParseRequest(der)
	if err != nil || perr != nil {
		w.Write(ocsp.MalformedRequestErrorResponse)
		log.Printf("malformed request")
		return
	}
	var ca *authority
	for _, c := range s.cas {
		if c.matches(req) {
			ca = c
			break
		}
	}
	if ca == nil {
		w.Header().Set("Content-Type", "application/ocsp-response")
		w.Write(ocsp.UnauthorizedErrorResponse)
		log.Printf("serial=%x unauthorized (no such issuer)", req.SerialNumber)
		return
	}
	idx, err := ca.load()
	if err != nil {
		w.Write(ocsp.InternalErrorErrorResponse)
		log.Printf("index: %v", err)
		return
	}
	now := time.Now().UTC()
	tpl := ocsp.Response{Status: ocsp.Good, SerialNumber: req.SerialNumber, ThisUpdate: now.Add(-time.Minute), NextUpdate: now.Add(s.validity)}
	state := "good"
	if rv, ok := idx[req.SerialNumber.String()]; ok {
		tpl.Status, tpl.RevokedAt, tpl.RevocationReason = ocsp.Revoked, rv.at, rv.reason
		state = "revoked"
	}
	t1 := time.Now()
	resp, err := ocsp.CreateResponse(ca.cert, ca.cert, tpl, ca.signer)
	if err != nil {
		w.Write(ocsp.InternalErrorErrorResponse)
		log.Printf("sign: %v", err)
		return
	}
	w.Header().Set("Content-Type", "application/ocsp-response")
	w.Write(resp)
	log.Printf("serial=%X %s sign_ms=%d total_ms=%d", req.SerialNumber, state, time.Since(t1).Milliseconds(), time.Since(t0).Milliseconds())
}

// kmsSigner is a crypto.Signer on a KMS RSA key.
type kmsSigner struct {
	api *kms.Client
	id  string
	pub crypto.PublicKey
}

func (k *kmsSigner) Public() crypto.PublicKey { return k.pub }
func (k *kmsSigner) Sign(_ io.Reader, digest []byte, o crypto.SignerOpts) ([]byte, error) {
	alg := types.SigningAlgorithmSpecRsassaPkcs1V15Sha256
	switch o.HashFunc() {
	case crypto.SHA1:
		return nil, fmt.Errorf("kms: SHA-1 signatures are not available")
	case crypto.SHA384:
		alg = types.SigningAlgorithmSpecRsassaPkcs1V15Sha384
	case crypto.SHA512:
		alg = types.SigningAlgorithmSpecRsassaPkcs1V15Sha512
	}
	out, err := k.api.Sign(context.Background(), &kms.SignInput{KeyId: &k.id, Message: digest, MessageType: types.MessageTypeDigest, SigningAlgorithm: alg})
	if err != nil {
		return nil, err
	}
	return out.Signature, nil
}

func readCert(path string) *x509.Certificate {
	b, err := os.ReadFile(path)
	if err != nil {
		log.Fatal(err)
	}
	blk, _ := pem.Decode(b)
	c, err := x509.ParseCertificate(blk.Bytes)
	if err != nil {
		log.Fatal(err)
	}
	return c
}

type list []string

func (l *list) String() string     { return strings.Join(*l, ",") }
func (l *list) Set(v string) error { *l = append(*l, v); return nil }

func main() {
	var cas list
	listen := flag.String("listen", "127.0.0.1:2560", "address")
	validity := flag.Duration("validity", 10*time.Minute, "nextUpdate - thisUpdate of a response")
	flag.Var(&cas, "ca", "<ca.pem>=<index.txt>=<kms key id or software key file> (repeatable)")
	flag.Parse()
	s := &server{validity: *validity}
	var kc *kms.Client
	for _, c := range cas {
		p := strings.SplitN(c, "=", 3)
		if len(p) != 3 {
			log.Fatalf("bad -ca %q", c)
		}
		a := &authority{cert: readCert(p[0]), indexPath: p[1]}
		if _, err := os.Stat(p[2]); err == nil { // a software key file (tests of a second generation)
			b, _ := os.ReadFile(p[2])
			blk, _ := pem.Decode(b)
			k, err := x509.ParsePKCS8PrivateKey(blk.Bytes)
			if err != nil {
				log.Fatal(err)
			}
			a.signer = k.(*rsa.PrivateKey)
		} else {
			if kc == nil {
				cfg, err := config.LoadDefaultConfig(context.Background())
				if err != nil {
					log.Fatal(err)
				}
				kc = kms.NewFromConfig(cfg)
			}
			out, err := kc.GetPublicKey(context.Background(), &kms.GetPublicKeyInput{KeyId: &p[2]})
			if err != nil {
				log.Fatal(err)
			}
			pub, _ := x509.ParsePKIXPublicKey(out.PublicKey)
			a.signer = &kmsSigner{api: kc, id: p[2], pub: pub}
		}
		s.cas = append(s.cas, a)
		log.Printf("serving %s", a.cert.Subject)
	}
	log.Printf("listening on %s", *listen)
	log.Fatal(http.ListenAndServe(*listen, s))
}
