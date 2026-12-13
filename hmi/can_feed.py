"""Event driven, non-blocking SocketCAN for the CE437 bench.

Only constructed by Dashboard. Preview never opens a device or a CAN socket.
"""
import socket
import struct
import time
from PySide6.QtCore import QObject, QSocketNotifier, QTimer, Qt

# Linux asm-generic/socket.h. The Pi runs 64-bit Linux. The timestamp ABI
# on a 32-bit kernel may differ, in which case we use the gap guard instead.
_TIMESTAMP = getattr(socket, "SO_TIMESTAMPNS", 35)
_TIMESPEC = struct.Struct("@ll")
_INTERVAL = 12  # coalesce bursts without delaying signals by one 100 ms tick


class CanFeed(QObject):
    def __init__(self, parent, interface, filters, on_ready):
        super().__init__(parent)
        self.sock = socket.socket(socket.AF_CAN, socket.SOCK_RAW, socket.CAN_RAW)
        self.notifier = None
        self.callback = on_ready
        self.stamped = False
        self.backlogged = False
        self._draining = False
        self.last_poll = time.monotonic()
        try:
            self.sock.setsockopt(socket.SOL_CAN_RAW, socket.CAN_RAW_FILTER, filters)
            self.sock.setblocking(False)
            if _TIMESPEC.size == 16:
                try:
                    self.sock.setsockopt(socket.SOL_SOCKET, _TIMESTAMP, 1)
                    self.stamped = True
                except OSError:
                    pass
            self.sock.bind((interface,))
            self.index = socket.if_nametoindex(interface)
            self.interface = interface
            self.check_at = 0.
            self.rearm = QTimer(self, singleShot=True, interval=_INTERVAL)
            self.rearm.setTimerType(Qt.TimerType.PreciseTimer)
            self.notifier = QSocketNotifier(self.sock.fileno(), QSocketNotifier.Type.Read, self)
            self.notifier.activated.connect(self._ready)
            self.rearm.timeout.connect(self._enable)
        except Exception:
            self.sock.close()
            self.deleteLater()
            raise

    def _ready(self, *_):
        # Disable first. Otherwise a permanently readable socket can starve Qt.
        if self.notifier is None:
            return
        self.notifier.setEnabled(False)
        self.callback()
        if self.notifier is not None:
            self.rearm.start()

    def _enable(self):
        if self.notifier is not None:
            self.notifier.setEnabled(True)

    def read_batch(self, now, size):
        if now >= self.check_at:
            self.check_at = now + .25
            if socket.if_nametoindex(self.interface) != self.index:
                raise OSError("CAN device replaced")
        long_gap = now - self.last_poll >= 1
        self.last_poll = now
        wall = time.time()
        result = []
        self.backlogged = self._draining
        for _ in range(128):
            try:
                frame, aux, flags, _ = self.sock.recvmsg(size, socket.CMSG_SPACE(_TIMESPEC.size))
            except BlockingIOError:
                self._draining = False
                return result
            if self.backlogged:
                continue
            if flags & (socket.MSG_TRUNC | socket.MSG_CTRUNC):
                continue
            age = None
            for layer, kind, data in aux:
                if layer == socket.SOL_SOCKET and kind == _TIMESTAMP and len(data) >= _TIMESPEC.size:
                    sec, ns = _TIMESPEC.unpack_from(data)
                    age = wall - (sec + ns / 1e9)
                    break
            # Never replay old "P" frames after the GUI was blocked or resumed.
            # If wall time jumped, ignore ambiguous stamps until the next batch.
            if age is None:
                if long_gap or self.stamped:
                    continue
                age = 0.
            if -.05 <= age < 1.:
                result.append((frame, now - max(0., age)))
        # At 21 packets/sec this burst can mean a kernel queue overflow,
        # including a lost D after P. Fail closed until we drain to EAGAIN.
        # Keep the healthy socket and the 128-frame GUI fairness bound.
        self.backlogged = True
        try:
            self.sock.recv(1, socket.MSG_PEEK)
        except BlockingIOError:
            self._draining = False
        else:
            self._draining = True
        return []

    def send(self, frame):
        if self.sock.send(frame) != len(frame):
            raise OSError("short CAN frame")

    def close(self):
        if self.notifier is not None:
            self.notifier.setEnabled(False)
            self.notifier = None
        self.rearm.stop()
        self.sock.close()
        self.deleteLater()
