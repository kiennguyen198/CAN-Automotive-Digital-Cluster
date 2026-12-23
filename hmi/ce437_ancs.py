"""Preview iPhone call notification bridge. Run with the system Python."""
import json
import os
import re
import struct
import sys
import time

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

BLUEZ = "org.bluez"
CHAR = BLUEZ + ".GattCharacteristic1"
ADV = BLUEZ + ".LEAdvertisement1"
OBJ = "org.freedesktop.DBus.ObjectManager"
PROPS = "org.freedesktop.DBus.Properties"
ANCS = "7905f431-b5ce-4e99-a40f-4b1e122d00d0"
NS = "9fbf120d-6301-42d9-8c58-25e699a21dbd"
DS = "22eac6e9-24d6-4bb5-be44-b36ace7c7bfb"
CP = "69d1d8f3-45e1-49a8-9821-9bbdfdaad9d9"
ADVPATH = "/com/ce437/preview/ancs"
PHONE = os.environ.get("CE437_ANCS_PHONE_PATH", "/org/bluez/hci0/dev_00_00_00_00_00_00")
EMPTY = dict(state="idle", name="", number="", accept=False, reject=False)
PHONE_APPS = {"com.apple.mobilephone", "com.apple.incallservice"}
NUMBER = re.compile(r"^\+?[\d\s().\-]{4,30}$")


class Advertisement(dbus.service.Object):
    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface):
        if interface != ADV:
            raise dbus.exceptions.DBusException("Unknown interface")
        return {"Type": dbus.String("peripheral"), "SolicitUUIDs": dbus.Array([ANCS], "s")}

    @dbus.service.method(ADV)
    def Release(self):
        self.released()


def decode_attrs(buffer, wanted):
    if len(buffer) < 5:
        return None
    command, uid = struct.unpack_from("<BI", buffer)
    if command != 0:
        raise ValueError("unexpected command")
    offset = 5
    attrs = {}
    for field in wanted:
        if len(buffer) < offset + 3:
            return None
        key, length = struct.unpack_from("<BH", buffer, offset)
        if key != field:
            raise ValueError("unexpected attribute")
        offset += 3
        if len(buffer) < offset + length:
            return None
        attrs[key] = buffer[offset:offset + length].decode("utf8", "replace").strip()
        offset += length
    return uid, attrs


class Bridge:
    def __init__(self, bus):
        self.bus = bus
        self.paths = {}
        self.subscribed = set()
        self.calls = {}
        self.pending = None
        self.last = None
        self.selected = None
        self.ready = False
        self.loop = GLib.MainLoop()
        self.ad = Advertisement(bus, ADVPATH)
        self.ad_pending = self.ad_registered = False
        self.ad.released = self.ad_released
        bus.add_signal_receiver(self.owner_changed, signal_name="NameOwnerChanged",
                                dbus_interface="org.freedesktop.DBus",
                                bus_name="org.freedesktop.DBus", arg0=BLUEZ)
        bus.add_signal_receiver(self.changed, signal_name="PropertiesChanged",
                                dbus_interface=PROPS, bus_name=BLUEZ, path_keyword="path")
        GLib.io_add_watch(sys.stdin, GLib.IO_IN | GLib.IO_HUP, self.input)
        GLib.timeout_add_seconds(3, self.refresh)

    def emit(self):
        chosen = next(((key, row) for key, row in reversed(list(self.calls.items()))
                       if row.get("display")), (None, None))
        self.selected, row = chosen
        payload = dict(row["display"]) if row else dict(EMPTY)
        payload.update(ready=self.ready, uid=self.selected)
        if payload != self.last:
            print(json.dumps(payload), flush=True)
            self.last = payload

    def iface(self, path, iface):
        return dbus.Interface(self.bus.get_object(BLUEZ, path), iface)

    def ad_released(self):
        self.ad_pending = self.ad_registered = False

    def owner_changed(self, name, old_owner, new_owner):
        # A BlueZ restart invalidates advertisement and notification handles.
        self.ad_released()
        self.reset()

    def registered(self):
        self.ad_registered = True
        self.ad_pending = False

    def failed(self, error):
        self.ad_pending = False
        print("ANCS advertise:", error.get_dbus_name(), file=sys.stderr, flush=True)

    def refresh(self):
        if not self.ad_registered and not self.ad_pending:
            self.ad_pending = True
            try:
                self.iface("/org/bluez/hci0", BLUEZ + ".LEAdvertisingManager1").RegisterAdvertisement(
                    ADVPATH, {}, reply_handler=self.registered, error_handler=self.failed, timeout=5)
            except dbus.DBusException as error:
                self.failed(error)
        try:
            objects = self.iface("/", OBJ).GetManagedObjects(timeout=3)
            dev = objects.get(PHONE, {}).get(BLUEZ + ".Device1", {})
            services = {p for p, v in objects.items() if str(p).startswith(PHONE + "/")
                        and v.get(BLUEZ + ".GattService1", {}).get("UUID") == ANCS}
            paths = {str(v[CHAR]["UUID"]): str(p) for p, v in objects.items()
                     if CHAR in v and v[CHAR].get("Service") in services
                     and dev.get("Connected") and dev.get("Paired")}
            if paths != self.paths:
                self.reset()
                self.paths = paths
            lost = {c for c in self.subscribed
                    if not objects[paths[c]][CHAR].get("Notifying", False)}
            if lost:
                self.subscribed.difference_update(lost)
                self.calls.clear()
                self.pending = None
            for characteristic in (DS, NS):
                if characteristic in paths and characteristic not in self.subscribed:
                    self.iface(paths[characteristic], CHAR).StartNotify(timeout=4)
                    self.subscribed.add(characteristic)
            self.ready = bool(NS in self.subscribed and DS in self.subscribed and CP in paths)
        except dbus.DBusException:
            self.ready = False
        if self.pending and time.monotonic() - self.pending[3] > 3:
            # A delayed fragment must not be parsed as part of a subsequent response.
            self.retry_pending()
        self.emit()
        self.fetch()
        return True

    def reset(self):
        self.calls.clear()
        self.paths.clear()
        self.subscribed.clear()
        self.pending = None
        self.ready = False
        self.emit()

    def changed(self, interface, changes, _invalid, path):
        if str(path) == PHONE and changes.get("Connected") == False:
            self.reset()
        data = bytes(changes.get("Value", []))
        if not data or interface != CHAR:
            return
        if path == self.paths.get(NS) and len(data) == 8:
            event, flags, category, _, uid = struct.unpack("<BBBBI", data)
            if category != 1:
                return
            if event == 2:
                self.calls.pop(uid, None)
            elif event in (0, 1):
                row = self.calls.setdefault(uid, {})
                row.update(flags=flags, fetch=True, retries=0)
            self.emit()
            self.fetch()
        elif path == self.paths.get(DS) and self.pending:
            uid, fields, buf, _ = self.pending
            buf.extend(data)
            try:
                decoded = decode_attrs(buf, fields)
                if not decoded and len(buf) <= 4096:
                    return
                if decoded and decoded[0] == uid and uid in self.calls:
                    self.details(uid, decoded[1])
            except ValueError:
                decoded = None
            if not decoded or decoded[0] != uid:
                self.retry_pending()
            self.pending = None
            self.emit()
            self.fetch()

    def write(self, data):
        self.iface(self.paths[CP], CHAR).WriteValue(dbus.ByteArray(data), {"type": "request"},
                                                   timeout=4)

    def retry_pending(self):
        row = self.calls.get(self.pending[0])
        self.pending = None
        if row and row.get("retries", 0) < 2:
            row.update(fetch=True, retries=row.get("retries", 0) + 1)
            print("ANCS: retry incoming attributes", file=sys.stderr, flush=True)

    def fetch(self):
        if not self.ready or self.pending:
            return
        for uid, row in self.calls.items():
            if not row.pop("fetch", False):
                continue
            fields = [0, 1, 2, 3]
            spec = bytes([0, 1, 120, 0, 2, 120, 0, 3, 160, 0])
            for bit, tag in ((8, 6), (16, 7)):
                if row["flags"] & bit:
                    fields.append(tag)
                    spec += bytes([tag])
            self.pending = (uid, fields, bytearray(), time.monotonic())
            try:
                self.write(struct.pack("<BI", 0, uid) + spec)
            except dbus.DBusException:
                self.retry_pending()
            break

    def details(self, uid, attrs):
        if attrs[0].lower() not in PHONE_APPS:
            return
        title = attrs.get(1, "")
        number = next((v for v in (title, attrs.get(2, ""), attrs.get(3, ""))
                       if NUMBER.fullmatch(v)), "")
        positive = attrs.get(6, "").casefold()
        negative = attrs.get(7, "").casefold()
        self.calls[uid]["display"] = dict(
            state="ringing", name=title if title != number else "", number=number,
            accept=positive in {"answer", "accept", "nhận", "chấp nhận", "trả lời"},
            reject=negative in {"decline", "reject", "từ chối"})

    def input(self, stream, condition):
        line = stream.readline()
        if not line:
            self.loop.quit()
            return False
        action = line.strip()
        uid = self.selected
        # UID can be included by the GUI to guard against call replacement on tap.
        if " " in action:
            action, key = action.split(" ", 1)
            if key != str(uid):
                return True
        if (action in ("accept", "reject") and uid in self.calls
                and self.calls[uid].get("display", {}).get(action)):
            try:
                self.write(struct.pack("<BIB", 2, uid, int(action == "reject")))
                self.calls[uid]["display"].update(accept=False, reject=False)
                self.emit()
            except dbus.DBusException:
                print("ANCS action failed", file=sys.stderr, flush=True)
        return True


if __name__ == "__main__":
    DBusGMainLoop(set_as_default=True)
    bridge = Bridge(dbus.SystemBus())
    bridge.refresh()
    bridge.loop.run()

