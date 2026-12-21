"""CE437 live GPS inputs. Never instantiated by UIT preview."""
import ipaddress
import math
import socket
import time
from PySide6.QtCore import QObject, Signal, Slot, Property, QSettings, QTimer, QIODevice
from PySide6.QtNetwork import QNetworkInterface
from PySide6.QtSerialPort import QSerialPort


def coordinate(value, hemi, positive, negative, limit):
    if hemi not in (positive, negative):
        raise ValueError
    deg, minutes = divmod(float(value), 100)
    point = deg + minutes / 60
    if not (0 <= point <= limit and 0 <= minutes < 60):
        raise ValueError
    return point if hemi == positive else -point


def decode(line):
    """Return UTC, lat, lon, course; None indicates an explicit no-fix."""
    body, checksum = line.strip().split(b'*')
    if not body.startswith(b'$') or len(checksum) != 2:
        raise ValueError
    check = 0
    for char in body[1:]:
        check ^= char
    if check != int(checksum, 16):
        raise ValueError
    f = body.decode('ascii').split(',')
    kind = f[0][3:]
    bearing = None
    if kind == 'RMC':
        if f[2] != 'A' or (len(f) > 12 and f[12] == 'N'):
            return None
        pos = 3
        bearing = -1.
        if f[8] and float(f[7] or 0) * 0.514444 >= 1.5:
            angle = float(f[8])
            if 0 <= angle < 360:
                bearing = angle
    elif kind == 'GGA':
        if f[6] not in ('1','2','3','4','5'):
            return None
        pos = 2
    else:
        raise ValueError
    utc = float(f[1])
    if not math.isfinite(utc) or not 0 <= utc < 240000:
        raise ValueError
    return (utc, coordinate(f[pos], f[pos+1], 'N','S',90),
            coordinate(f[pos+2], f[pos+3], 'E','W',180), bearing)


def wifi():
    for entry in QNetworkInterface.interfaceFromName('wlan0').addressEntries():
        if entry.ip().toIPv4Address():
            ip = entry.ip().toString()
            if ipaddress.ip_address(ip).is_private:
                return ipaddress.ip_interface(f'{ip}/{entry.prefixLength()}')
    return None


class GPS(QObject):
    changed = Signal()
    fix = Signal(float, float, float)
    lost = Signal()
    modes = ('Auto', 'External GPS', 'Phone GPS')

    def __init__(self, parent, port='/dev/ttyAMA0', network=wifi, udp_port=4123, settings=None):
        super().__init__(parent)
        self.settings = settings or QSettings('CE437','Infotainment')
        self.choice = self.settings.value('gps/source','Auto')
        if self.choice not in self.modes:
            self.choice = 'Auto'
        self.serial = QSerialPort(self)
        self.serial.setPortName(port)
        self.serial.setBaudRate(9600)
        self.serial.setReadBufferSize(8192)
        self.network, self.port = network, udp_port
        self.addr = self.udp = self.peer = None
        self.fixes, self.seen, self.bearings = {}, {}, {}
        self.last = None
        self.retry = 0
        self.info = {}
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.poll)
        self.timer.start(100)
        self.poll()

    @Property('QVariantMap', notify=changed)
    def status(self):
        return self.info

    @Slot(str)
    def select(self, choice):
        if choice in self.modes and choice != self.choice:
            self.choice = choice
            self.settings.setValue('gps/source', choice)
            self.retry = 0
            self.poll()

    def close_phone(self):
        if self.udp:
            self.udp.close()
        self.udp = self.peer = None
        self.fixes.pop('Phone', None)
        self.seen.pop('Phone', None)

    @Slot()
    def stop(self):
        self.timer.stop()
        self.close_phone()
        if self.serial.isOpen():
            self.serial.close()

    def connect_inputs(self):
        if self.choice == 'Phone GPS':
            if self.serial.isOpen():
                self.serial.close()
            self.fixes.pop('NEO', None)
            self.seen.pop('NEO', None)
        elif not self.serial.isOpen():
            self.serial.open(QIODevice.ReadOnly)
        addr = self.network()
        if addr != self.addr or self.choice == 'External GPS':
            self.close_phone()
            self.addr = addr
        if addr and self.choice != 'External GPS' and not self.udp:
            sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            try:
                sock.setblocking(False)
                sock.bind((str(addr.ip), self.port))
                self.udp = sock
            except OSError:
                sock.close()

    def ingest(self, name, line, now):
        try:
            data = decode(line)
        except (ValueError, IndexError, OverflowError):
            return False
        self.seen[name] = now
        if data is None:
            self.fixes.pop(name, None)
            return False
        stamp, lat, lon, course = data
        old = self.fixes.get(name)
        if old and stamp == old[1] and now-old[0] >= 5:
            return False
        if course is not None and (not old or old[1] != stamp or old[4] != course):
            self.bearings[name] = now
        if old and now-old[0] < 5:
            diff = stamp-old[1]
            if -230000 < diff < 0 or diff > 230000:
                return False
            if course is None and now-self.bearings.get(name,-10) < 2:
                course = old[4]
            if not diff:
                now = old[0]
        self.fixes[name] = (now, stamp, lat, lon, -1. if course is None else course)
        return True

    def poll(self):
        now = time.monotonic()
        if now >= self.retry:
            self.retry = now + 2
            self.connect_inputs()
        if self.serial.isOpen():
            if self.serial.error() == QSerialPort.ResourceError:
                self.serial.close()
            else:
                for _ in range(32):
                    if not self.serial.canReadLine():
                        break
                    self.ingest('NEO', bytes(self.serial.readLine(512)), now)
        if self.udp:
            for _ in range(12):
                try:
                    packet, (ip, _) = self.udp.recvfrom(2048)
                except BlockingIOError:
                    break
                except OSError:
                    self.close_phone()
                    break
                if ipaddress.ip_address(ip) not in self.addr.network:
                    continue
                if self.peer and self.peer != ip and now-self.fixes.get('Phone',(-10,))[0] < 5:
                    continue
                for line in packet.splitlines()[:12]:
                    if self.ingest('Phone', line, now):
                        self.peer = ip
        def fresh(src):
            return src in self.fixes and now-self.fixes[src][0] < 5
        active = next((src for src in ('NEO','Phone') if fresh(src)), '')
        item = (active, self.fixes[active]) if active else None
        if item != self.last:
            self.last = item
            if item:
                self.fix.emit(*item[1][2:])
            else:
                self.lost.emit()
        def label(src, available, error):
            if fresh(src):
                return 'Position acquired'
            if not available:
                return error
            return 'No fix' if now-self.seen.get(src,-10) < 5 else 'Waiting for data'
        info = dict(mode=self.choice, active=active,
                    neo=label('NEO',self.serial.isOpen(),'UART unavailable') if self.choice != 'Phone GPS' else 'Off',
                    phone=label('Phone',self.udp,'Port busy' if self.addr else 'Connect Wi-Fi') if self.choice != 'External GPS' else 'Off',
                    endpoint=f'{self.addr.ip}:{self.port}' if self.udp else '')
        if info != self.info:
            self.info = info
            self.changed.emit()

    @Slot()
    def current(self):
        if self.last and time.monotonic()-self.last[1][0] < 5:
            self.fix.emit(*self.last[1][2:])

