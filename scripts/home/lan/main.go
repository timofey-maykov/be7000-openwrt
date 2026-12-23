// LAN-only carrier for the existing pinned TLS client. Never terminate TLS here.
package main

import (
	"context"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"encoding/hex"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"sync"
	"syscall"
	"time"
)

const origin = "https://beamwrt.cc"

type stream struct {
	net.Conn
	reader, writer sync.Mutex
	expires        time.Time
}

var mu sync.Mutex
var streams = map[string]*stream{}

func drop(id string, s *stream) {
	mu.Lock()
	defer mu.Unlock()
	if streams[id] == s {
		delete(streams, id)
		s.Close()
	}
}
func handle(w http.ResponseWriter, r *http.Request) {
	peer, _, _ := net.SplitHostPort(r.RemoteAddr)
	badHost := r.Host != r.Context().Value(http.LocalAddrContextKey).(net.Addr).String()
	if r.TLS != nil {
		badHost = r.Host != tlsName+":18787" || (r.TLS.ServerName != tlsName && !(r.TLS.ServerName == "" && net.ParseIP(tlsName) != nil))
	}
	if !net.ParseIP(peer).IsPrivate() || badHost || r.Header.Get("Origin") != origin {
		w.WriteHeader(403)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("Access-Control-Allow-Origin", origin)
	if r.Method == "OPTIONS" {
		w.Header().Set("Access-Control-Allow-Methods", "POST")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type, X-Beam-Stream")
		w.Header().Set("Access-Control-Allow-Private-Network", "true")
		w.WriteHeader(204)
		return
	}
	if r.Method != "POST" || r.Header.Get("Content-Type") != "application/octet-stream" {
		w.WriteHeader(403)
		return
	}
	id := r.Header.Get("X-Beam-Stream")
	if r.URL.Path == "/open" {
		mu.Lock()
		defer mu.Unlock()
		if len(streams) >= 6 {
			w.WriteHeader(429)
			return
		}
		// Use the same pinned identity as the relay whenever it is provisioned.
		// Never silently change identity on a timeout or a refused connection.
		endpoint := "127.0.0.1:443"
		if _, err := os.Stat("/etc/beam-remote/luci-cert.pem"); !os.IsNotExist(err) {
			endpoint = "127.0.0.1:8443"
		}
		c, e := net.DialTimeout("tcp4", endpoint, time.Second)
		if e != nil {
			w.WriteHeader(503)
			return
		}
		var key [24]byte
		if _, e = rand.Read(key[:]); e != nil {
			c.Close()
			w.WriteHeader(500)
			return
		}
		id = hex.EncodeToString(key[:])
		streams[id] = &stream{Conn: c, expires: time.Now().Add(30 * time.Second)}
		io.WriteString(w, id)
		return
	}
	mu.Lock()
	s := streams[id]
	if s != nil {
		s.expires = time.Now().Add(30 * time.Second)
	}
	mu.Unlock()
	if s == nil {
		w.WriteHeader(410)
		return
	}
	switch r.URL.Path {
	case "/close":
		drop(id, s)
	case "/send":
		if !s.writer.TryLock() {
			w.WriteHeader(409)
			return
		}
		defer s.writer.Unlock()
		b, e := io.ReadAll(http.MaxBytesReader(w, r.Body, 65536))
		if e != nil || len(b) == 0 {
			w.WriteHeader(400)
			return
		}
		s.SetWriteDeadline(time.Now().Add(5 * time.Second))
		if _, e = s.Write(b); e != nil {
			drop(id, s)
			w.WriteHeader(502)
			return
		}
	case "/poll":
		if !s.reader.TryLock() {
			w.WriteHeader(409)
			return
		}
		defer s.reader.Unlock()
		b := make([]byte, 65536)
		s.SetReadDeadline(time.Now().Add(4 * time.Second))
		n, e := s.Read(b)
		if n > 0 {
			w.Header().Set("Content-Type", "application/octet-stream")
			w.Write(b[:n])
			return
		}
		if ne, ok := e.(net.Error); ok && ne.Timeout() {
			w.WriteHeader(204)
			return
		}
		drop(id, s)
		w.WriteHeader(410)
	default:
		w.WriteHeader(404)
	}
}

var tlsName string

func main() {
	if (len(os.Args) != 3 && len(os.Args) != 4) || !net.ParseIP(os.Args[2]).IsPrivate() {
		log.Fatal("expected LAN interface and private IPv4")
	}
	port := ":18785"
	var config *tls.Config
	if len(os.Args) == 4 {
		tlsName = os.Args[3]
		pair, err := tls.LoadX509KeyPair("/etc/beam-home-tls/fullchain.pem", "/etc/beam-home-tls/key.pem")
		if err != nil {
			log.Fatal(err)
		}
		leaf, err := x509.ParseCertificate(pair.Certificate[0])
		if err != nil || leaf.VerifyHostname(tlsName) != nil {
			log.Fatal("LAN certificate name mismatch")
		}
		config = &tls.Config{MinVersion: tls.VersionTLS13, Certificates: []tls.Certificate{pair}}
		port = ":18787"
	}
	lc := net.ListenConfig{Control: func(_, _ string, c syscall.RawConn) error {
		var err error
		if e := c.Control(func(fd uintptr) {
			err = syscall.SetsockoptString(int(fd), syscall.SOL_SOCKET, syscall.SO_BINDTODEVICE, os.Args[1])
		}); e != nil {
			return e
		}
		return err
	}}
	l, e := lc.Listen(context.Background(), "tcp4", os.Args[2]+port)
	if e != nil {
		log.Fatal(e)
	}
	go func() {
		for now := range time.Tick(5 * time.Second) {
			mu.Lock()
			for id, s := range streams {
				if now.After(s.expires) {
					delete(streams, id)
					s.Close()
				}
			}
			mu.Unlock()
		}
	}()
	srv := http.Server{Handler: http.HandlerFunc(handle), ReadTimeout: 6 * time.Second, WriteTimeout: 14 * time.Second, IdleTimeout: 12 * time.Second, MaxHeaderBytes: 8192}
	if config != nil {
		l = tls.NewListener(l, config)
	}
	log.Fatal(srv.Serve(l))
}
