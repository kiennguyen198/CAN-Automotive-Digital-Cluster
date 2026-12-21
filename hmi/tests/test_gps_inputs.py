import ipaddress
import os
import pty
import socket
import tempfile
import unittest
from unittest.mock import patch
from PySide6.QtCore import QCoreApplication, QSettings
from gps_inputs import GPS, decode


def sentence(payload):
    data = payload.encode()
    checksum = 0
    for b in data:
        checksum ^= b
    return b'$%s*%02X\r\n' % (data, checksum)


def neo(t='120000'):
    return sentence(f'GPGGA,{t},1052.2168,N,10648.2040,E,1,07,1.0,10,M,0,M,,')


def phone(t='120000'):
    return sentence(f'GPRMC,{t},A,1052.3000,N,10648.3000,E,8.0,90,191226,,,A')


class InputTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QCoreApplication.instance() or QCoreApplication([])

    def setUp(self):
        self.master, self.slave = pty.openpty()
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.tmp = tempfile.TemporaryDirectory()
        self.settings = QSettings(self.tmp.name+'/test.ini', QSettings.IniFormat)
        self.net = ipaddress.ip_interface('127.0.0.1/8')
        self.g = GPS(self.app, os.ttyname(self.slave), lambda:self.net, 0, self.settings)
        self.g.timer.stop()
        self.lost = []
        self.g.lost.connect(lambda:self.lost.append(1))

    def tearDown(self):
        self.g.stop()
        self.sock.close()
        os.close(self.master)
        os.close(self.slave)
        self.tmp.cleanup()

    def serial(self, data):
        os.write(self.master,data)
        self.assertTrue(self.g.serial.waitForReadyRead(300))
        self.g.poll()

    def udp(self, data):
        self.sock.sendto(data,self.g.udp.getsockname())
        self.g.poll()

    def test_signal_priority_and_loss(self):
        self.udp(phone())
        self.assertEqual(self.g.status['active'],'Phone')
        self.serial(neo())
        self.assertEqual(self.g.status['active'],'NEO')
        self.serial(sentence('GPGGA,120001,,,,,0,00,,,,,,,'))
        self.assertEqual(self.g.status['active'],'Phone')
        self.assertFalse(self.lost)
        self.serial(neo('120002'))
        self.assertEqual(self.g.status['active'],'NEO')

    def test_stale_and_frozen(self):
        with patch('gps_inputs.time.monotonic',return_value=100) as tick:
            self.serial(neo())
            tick.return_value=104
            self.udp(phone())
            tick.return_value=105.1
            self.serial(neo())
            self.assertEqual(self.g.status['active'],'Phone')
            tick.return_value=110
            self.udp(phone())
            self.assertEqual(self.g.status['active'],'')
            self.assertEqual(len(self.lost),1)

    def test_modes_and_persistence(self):
        self.udp(phone())
        self.g.select('External GPS')
        self.assertIsNone(self.g.udp)
        self.assertEqual(self.g.status['active'],'')
        self.serial(neo())
        self.g.select('Phone GPS')
        self.assertFalse(self.g.serial.isOpen())
        self.assertEqual(self.g.status['active'],'')
        self.assertEqual(self.settings.value('gps/source'),'Phone GPS')
        self.udp(phone())
        self.assertEqual(self.g.status['active'],'Phone')

    def test_reconnect(self):
        self.udp(phone())
        self.net = None
        self.g.retry = 0
        self.g.poll()
        self.assertEqual(self.g.status['active'],'')
        self.net = ipaddress.ip_interface('127.0.0.1/8')
        self.g.retry = 0
        self.g.poll()
        self.udp(phone())
        self.assertEqual(self.g.status['active'],'Phone')

    def test_parse(self):
        self.assertAlmostEqual(decode(neo())[1],10.87028)
        self.assertEqual(decode(phone())[3],90)
        self.assertIsNone(decode(sentence('GPRMC,120000,V,,,,,,,,,,')))
        self.udp(b'$GPRMC,broken*01\r\n'+sentence('GPGGA,115959,9100,N,10600,E,1'))
        self.assertEqual(self.g.status['active'],'')

