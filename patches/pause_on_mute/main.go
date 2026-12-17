package main

import (
	"bufio"
	"bytes"
	"encoding/binary"
	"encoding/hex"
	"flag"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"sync"
	"syscall"
	"time"
)

const (
	dbusSocket = "/tmp/dbus_hmi_socket"
	listenAddr = "127.0.0.1:8089"
	cpDest     = "com.jci.carplay"
	cpPath     = "/com/jci/carplay"
	cpIface    = "com.jci.carplay"
)

type dbusConn struct {
	conn   net.Conn
	r      *bufio.Reader
	serial uint32
	mu     sync.Mutex
}

func dialDBus(sock string) (*dbusConn, error) {
	c, err := net.Dial("unix", sock)
	if err != nil {
		return nil, err
	}
	r := bufio.NewReader(c)
	uidHex := hex.EncodeToString([]byte(fmt.Sprintf("%d", os.Getuid())))
	if _, err := fmt.Fprintf(c, "\x00AUTH EXTERNAL %s\r\n", uidHex); err != nil {
		c.Close()
		return nil, err
	}
	line, err := r.ReadString('\n')
	if err != nil || !strings.HasPrefix(line, "OK ") {
		c.Close()
		return nil, fmt.Errorf("dbus auth failed: %q (%v)", line, err)
	}
	if _, err := io.WriteString(c, "BEGIN\r\n"); err != nil {
		c.Close()
		return nil, err
	}
	dc := &dbusConn{conn: c, r: r}
	if err := dc.sendCall("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "Hello", "", nil); err != nil {
		c.Close()
		return nil, err
	}
	if _, _, err := dc.readMsg(); err != nil {
		c.Close()
		return nil, err
	}
	return dc, nil
}

func pad(buf *bytes.Buffer, align int) {
	for buf.Len()%align != 0 {
		buf.WriteByte(0)
	}
}

func writeString(buf *bytes.Buffer, s string) {
	pad(buf, 4)
	_ = binary.Write(buf, binary.LittleEndian, uint32(len(s)))
	buf.WriteString(s)
	buf.WriteByte(0)
}

func writeSig(buf *bytes.Buffer, s string) {
	buf.WriteByte(byte(len(s)))
	buf.WriteString(s)
	buf.WriteByte(0)
}

func writeHeaderField(fields *bytes.Buffer, code byte, sig string, val string) {
	pad(fields, 8)
	fields.WriteByte(code)
	writeSig(fields, sig)
	if sig == "g" {
		writeSig(fields, val)
	} else {
		writeString(fields, val)
	}
}

func (d *dbusConn) sendCall(dest, path, iface, member, bodySig string, body []byte) error {
	d.serial++
	serial := d.serial

	var fields bytes.Buffer
	writeHeaderField(&fields, 1, "o", path)
	writeHeaderField(&fields, 2, "s", iface)
	writeHeaderField(&fields, 3, "s", member)
	writeHeaderField(&fields, 6, "s", dest)
	if bodySig != "" {
		writeHeaderField(&fields, 8, "g", bodySig)
	}

	var hdr bytes.Buffer
	hdr.WriteByte('l')
	hdr.WriteByte(1)
	hdr.WriteByte(0)
	hdr.WriteByte(1)
	_ = binary.Write(&hdr, binary.LittleEndian, uint32(len(body)))
	_ = binary.Write(&hdr, binary.LittleEndian, serial)
	_ = binary.Write(&hdr, binary.LittleEndian, uint32(fields.Len()))
	hdr.Write(fields.Bytes())
	pad(&hdr, 8)
	hdr.Write(body)

	_, err := d.conn.Write(hdr.Bytes())
	return err
}

func (d *dbusConn) readMsg() (byte, []byte, error) {
	var fixed [16]byte
	if _, err := io.ReadFull(d.r, fixed[:]); err != nil {
		return 0, nil, err
	}
	msgType := fixed[1]
	bodyLen := binary.LittleEndian.Uint32(fixed[4:8])
	fieldsLen := binary.LittleEndian.Uint32(fixed[12:16])
	paddedFields := (fieldsLen + 7) &^ 7
	rest := make([]byte, paddedFields+bodyLen)
	if _, err := io.ReadFull(d.r, rest); err != nil {
		return 0, nil, err
	}
	return msgType, rest[paddedFields:], nil
}

func (d *dbusConn) pressCarPlayKey(keyType uint32, pressed bool) error {
	var body bytes.Buffer
	_ = binary.Write(&body, binary.LittleEndian, keyType)
	var b uint32
	if pressed {
		b = 1
	}
	_ = binary.Write(&body, binary.LittleEndian, b)
	if err := d.sendCall(cpDest, cpPath, cpIface, "PressKey", "(ub)", body.Bytes()); err != nil {
		return err
	}
	mtype, resp, err := d.readMsg()
	if err != nil {
		return err
	}
	if mtype == 3 {
		return fmt.Errorf("dbus error reply: %q", string(resp))
	}
	return nil
}

func sendPlayPauseFresh(sock string) error {
	dc, err := dialDBus(sock)
	if err != nil {
		return err
	}
	defer dc.conn.Close()
	if err := dc.pressCarPlayKey(7, true); err != nil {
		return err
	}
	time.Sleep(60 * time.Millisecond)
	return dc.pressCarPlayKey(7, false)
}

func main() {
	pressKey := flag.Int("press", 0, "Send a single CarPlay PressKey(keyType, true/false) and exit")
	sock := flag.String("sock", dbusSocket, "D-Bus unix socket path")
	flag.Parse()

	if *pressKey > 0 {
		dc, err := dialDBus(*sock)
		if err != nil {
			fmt.Fprintf(os.Stderr, "dialDBus failed: %v\n", err)
			os.Exit(1)
		}
		defer dc.conn.Close()
		if err := dc.pressCarPlayKey(uint32(*pressKey), true); err != nil {
			fmt.Fprintf(os.Stderr, "PressKey(%d, true) failed: %v\n", *pressKey, err)
			os.Exit(1)
		}
		time.Sleep(60 * time.Millisecond)
		if err := dc.pressCarPlayKey(uint32(*pressKey), false); err != nil {
			fmt.Fprintf(os.Stderr, "PressKey(%d, false) failed: %v\n", *pressKey, err)
			os.Exit(1)
		}
		fmt.Printf("OK: PressKey(%d, true/false) accepted by com.jci.carplay\n", *pressKey)
		return
	}

	signal.Ignore(syscall.SIGHUP)

	var mu sync.Mutex
	pausedByMute := false
	lastEvent := time.Time{}

	logEvent := func(msg string) {
		f, err := os.OpenFile("/tmp/pause_on_mute.log", os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0644)
		if err == nil {
			fmt.Fprintf(f, "[%s] %s\n", time.Now().Format("15:04:05"), msg)
			f.Close()
		}
	}
	logEvent("HTTP bridge listening on " + listenAddr)

	http.HandleFunc("/mute", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		mu.Lock()
		defer mu.Unlock()
		if !pausedByMute && time.Since(lastEvent) > 300*time.Millisecond {
			err := sendPlayPauseFresh(*sock)
			logEvent(fmt.Sprintf("MUTE -> PressKey(7) err=%v", err))
			if err == nil {
				pausedByMute = true
				lastEvent = time.Now()
			}
		}
		_, _ = w.Write([]byte("ok"))
	})

	http.HandleFunc("/unmute", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		mu.Lock()
		defer mu.Unlock()
		if pausedByMute && time.Since(lastEvent) > 300*time.Millisecond {
			err := sendPlayPauseFresh(*sock)
			logEvent(fmt.Sprintf("UNMUTE -> PressKey(7) err=%v", err))
			if err == nil {
				pausedByMute = false
				lastEvent = time.Now()
			}
		}
		_, _ = w.Write([]byte("ok"))
	})

	_ = http.ListenAndServe(listenAddr, nil)
}
