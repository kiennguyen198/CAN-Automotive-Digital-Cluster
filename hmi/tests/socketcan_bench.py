"""Exercise the CE437 HMI transport against a Linux vcan node only.

Run with --can vc437qa. Never send synthetic frames to a physical adapter.
"""
import argparse
import json
import struct
import subprocess
import sys
import socket
import time
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))

from PySide6.QtCore import QCoreApplication,QObject,QTimer,Qt
import app
from can_feed import CanFeed

def socket_for_test(interface):
    if interface != "vc437qa":
        raise RuntimeError("Only the isolated CE437 test bus is allowed")
    card = json.loads(subprocess.check_output(["ip","-details","-json","link","show",interface]))[0]
    if card["linkinfo"]["info_kind"] != "vcan":
        raise RuntimeError("Physical devices are not allowed")
    sender = socket.socket(socket.AF_CAN,socket.SOCK_RAW,socket.CAN_RAW)
    sender.bind((interface,))
    if socket.if_nametoindex(interface) != card["ifindex"]:
        sender.close()
        raise RuntimeError("Device changed")
    sender.setblocking(False)
    return sender

def drive(gear=0, speed=0, flags=1, phase=0):
    raw=struct.pack("<HBBB",speed,gear,flags,phase)
    return app.FRAME.pack(app.DRIVE,len(raw),raw)

def packet(identifier,*values):
    return app.FRAME.pack(identifier,len(values),bytes(values))

def main(interface):
    qt=QCoreApplication([])
    s=socket_for_test(interface)
    measurements=[]
    arrived=[]
    sent={}
    failures=[]
    def verify(title,ok):
        print("PASS" if ok else "FAIL",title)
        if not ok:failures.append(title)
    def read():
        t=time.monotonic()
        for data,observed in feed.read_batch(t,app.FRAME.size):
            i,l,p=app.FRAME.unpack(data)
            arrived.append((i,p))
            if i==app.DRIVE:
                spd=struct.unpack_from('<H',p)[0]
                if spd in sent:measurements.append(1000*(t-sent[spd]))
    feed=CanFeed(qt,interface,app.CAN_FILTERS,read)
    def send(index):
        sent[index]=time.monotonic()
        s.send(drive(3,index))
        s.send(packet(app.BELTS,2,2,2))
        s.send(packet(0x100,0,0,0))
    def wrapup():
        verify("kernel timestamps",feed.stamped)
        verify("filter",len(arrived)==120 and all(i in (app.DRIVE,app.BELTS) for i,p in arrived))
        verify("every 20ms drive update received",len(measurements)==60)
        if measurements:
            times=sorted(measurements)
            print("receive_ms n=%s median=%.2f p95=%.2f max=%.2f"%(len(times),times[len(times)//2],times[int(len(times)*.95)],times[-1]))
        # Emulate a GUI blocked longer than the driving data lifetime.
        s.send(drive(0))
        time.sleep(1.16)
        s.send(drive(3,800))
    def finish():
        verify("queued stale P discarded after a simulated stall",len(arrived)==121 and arrived[-1][1][2]==3)
        feed.send(packet(app.COMMAND,41,1,1))
        verify("command frame format",s.recv(16)==packet(app.COMMAND,41,1,1))
        # Fill the virtual receive queue while the UI is deliberately idle.
        # A D at the end may be dropped by the kernel. Never publish stale P.
        try:
            for size in (128, 160, 512, 2000):
                for _ in range(size - 1):
                    s.send(drive(0))
                s.send(drive(3, 400))
                samples = []
                for _ in range(18):
                    samples.extend(feed.read_batch(time.monotonic(), app.FRAME.size))
                    if not feed.backlogged:
                        break
                verify(f"no intermediate P at burst {size}", not samples and not feed.backlogged)
                s.send(drive(3, 400))
                fresh = feed.read_batch(time.monotonic(), app.FRAME.size)
                verify(f"same socket recovers at burst {size}", len(fresh) == 1 and fresh[0][0] == drive(3,400))
        except OSError as exc:
            verify(f"virtual CAN burst failed {exc}", False)
        feed.close()
        s.close()
        qt.quit()
    timers=[]
    for idx in range(60):
        tm=QTimer(qt)
        tm.setTimerType(Qt.PreciseTimer)
        tm.setSingleShot(True)
        tm.timeout.connect(lambda n=idx:send(n))
        tm.start(40+idx*20)
        timers.append(tm)
    for delay,fn in [(1350,wrapup),(2730,finish)]:
        tm=QTimer(qt,singleShot=True)
        tm.setTimerType(Qt.PreciseTimer)
        tm.timeout.connect(fn)
        tm.start(delay)
        timers.append(tm)
    qt.exec()
    return 1 if failures else 0

if __name__=="__main__":
    options=argparse.ArgumentParser()
    options.add_argument("--can",required=True)
    raise SystemExit(main(options.parse_args().can))
