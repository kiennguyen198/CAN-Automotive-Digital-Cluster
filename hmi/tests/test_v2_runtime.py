"""CE437 V2 offline regression tests. No hardware, sound or network required."""
import struct
import unittest
from unittest.mock import patch

import app
import guidance_mix
from ce437_phone_audio import has_phone_audio


class Signals:
    """Only the state transitions from Dashboard. Never opens a CAN socket."""
    receive = app.Dashboard.receive
    signalHealth = app.Dashboard.signalHealth
    parkedNow = app.Dashboard.parkedNow
    control = app.Dashboard.control
    previewGear = app.LaptopPreview.previewGear
    previewSpeed = app.LaptopPreview.previewSpeed
    previewInput = app.LaptopPreview.previewInput
    previewSensor = app.LaptopPreview.previewSensor
    def tick(self):
        app.LaptopPreview.can_tick(self, self.clock)
    def publish(self):
        pass
    can_tick = app.Dashboard.can_tick
    finish_command_if_confirmed = app.Dashboard.finish_command_if_confirmed
    command_feedback = app.Dashboard.command_feedback

    def __init__(self):
        self.bus = self
        self.parkInterrupted = unittest.mock.Mock()
        self.interface = "unit"
        self._last_state = False
        self.started = self.clock = 10.
        self.welcome_started = None
        self.preview_ignition = True
        self.data = app.EMPTY.copy()
        self.last_drive = self.last_climate = self.last_belts = float("-inf")
        self.moving = self.had_drive_data = False
        self.pending = None
        self.feedback = ""
        self.temperature_alert = app.ClimateAlert(16, 35, 2)
        self.humidity_alert = app.ClimateAlert(30, 75, 5)

    def read_batch(self, now, size):
        return []

    def push(self, ident, payload, now=10.):
        self.receive(app.FRAME.pack(ident, len(payload), payload), now)

    def drive(self, speed=0, gear=0, flags=1, now=10.):
        self.push(app.DRIVE, struct.pack("<HBB", speed, gear, flags), now)


class TestVehicle(unittest.TestCase):
    def setUp(self):
        self.s = Signals()

    def test_unknown_speed_is_not_park(self):
        self.s.can_tick(10.)
        self.assertFalse(self.s.data["parked"])
        self.assertEqual(self.s.data["speed"], -1)

    def test_park_needs_zero_raw_speed_and_p(self):
        for spd, gear, parked in [(0,0,True),(1,0,False),(0,3,False),(0,1,False),(0,2,False)]:
            with self.subTest(spd=spd, gear=gear):
                self.s.drive(spd, gear)
                self.assertEqual(self.s.data["parked"], parked)

    def test_bad_frames_cannot_refresh_parking(self):
        self.s.drive()
        self.s.can_tick(10.5)
        self.s.drive(3001, 0, now=10.9)
        self.s.drive(0, 4, now=10.9)
        self.s.receive(b"\0",10.9)
        self.s.push(app.DRIVE | 0x80000000,b"\0"*4,10.9)
        self.s.can_tick(11.)
        self.assertFalse(self.s.data["parked"])
        self.assertEqual(self.s.data["speed"], -1)
        self.assertTrue(self.s.had_drive_data)

    def test_confirm_hazard_requires_ack_and_observation(self):
        for order in [(0,1),(1,0)]:
            with self.subTest(order=order):
                self.s.pending = app.PendingCommand(78,1,True,11.)
                steps = [lambda: self.s.drive(flags=3),lambda: self.s.push(app.ACK,bytes([78,1,0]))]
                steps[order[0]]()
                self.assertIsNotNone(self.s.pending)
                steps[order[1]]()
                self.assertIsNone(self.s.pending)
                self.assertIn("Confirmed", self.s.feedback)

    def test_buffered_drive_and_ack_preceding_command_do_not_count(self):
        self.s.pending = app.PendingCommand(11,1,True,11.,issued=10.)
        self.s.drive(flags=3,now=9.9)
        self.s.push(app.ACK,bytes([11,1,0]),9.99)
        self.assertFalse(self.s.pending.acknowledged)
        self.assertFalse(self.s.pending.observed)
        self.s.push(app.ACK,bytes([11,1,0]),10.1)
        self.assertIsNotNone(self.s.pending)
        self.s.drive(flags=3,now=10.2)
        self.assertIsNone(self.s.pending)

    def test_loss_cancels_command_and_needs_fresh_input(self):
        self.s.drive()
        self.s.can_tick(10.)
        self.s.pending = app.PendingCommand(45,1,True,11.98,issued=10.98)
        self.s.can_tick(11.01)
        self.assertIsNone(self.s.pending)
        self.assertFalse(self.s.data["parked"])
        self.assertFalse(self.s.data["hazards"])
        self.s.push(app.ACK,bytes([45,1,0]),11.1)
        self.assertIn("lost",self.s.feedback)

    def test_wrong_and_expired_ack(self):
        self.s.pending = app.PendingCommand(11,1,True,11.)
        self.s.drive(flags=3)
        for seq,cmd,ts in [(12,1,10.),(11,2,10.),(11,1,11.)]:
            self.s.push(app.ACK,bytes([seq,cmd,0]),ts)
            self.assertFalse(self.s.pending.acknowledged)

    def test_rejected_command_does_not_flip_hazards(self):
        self.s.pending = app.PendingCommand(31,1,True,11.)
        self.s.push(app.ACK,bytes([31,1,1]))
        self.assertIsNone(self.s.pending)
        self.assertFalse(self.s.data["hazards"])
        self.assertIn("Rejected",self.s.feedback)

    def test_frames_must_be_fresh_at_the_moment_of_the_action(self):
        self.s.drive()
        with patch("app.time.monotonic", return_value=10.97):
            self.assertTrue(self.s.parkedNow())
        with patch("app.time.monotonic", return_value=11):
            self.assertFalse(self.s.parkedNow())
            self.s.control(2)
            self.assertIn("Fresh", self.s.feedback)
            self.assertIsNone(self.s.pending)

    def test_exit_checks_freshness_at_action_and_never_assumes_park_after_loss(self):
        can_exit = lambda: app.Dashboard.canLeaveDashboard(self.s)
        self.assertTrue(can_exit())  # no hardware connected yet
        with patch("app.time.monotonic", return_value=10.1):
            self.s.drive()
            self.s.can_tick(10.)
            self.assertTrue(can_exit())
            for flags in (3, 9, 17, 33):
                self.s.drive(flags=flags)
                self.assertFalse(can_exit())
            for gear, speed in ((0,1), (1,0), (2,0), (3,0), (3,300)):
                self.s.drive(speed=speed, gear=gear)
                self.assertFalse(can_exit())
            self.s.drive()
            self.s.pending = app.PendingCommand(1,1,True,11.)
            self.assertFalse(can_exit())
            self.s.pending = None
        with patch("app.time.monotonic", return_value=11.1):
            self.assertFalse(can_exit())
            self.s.can_tick(11.1)
            self.assertFalse(can_exit())

    def test_overload_is_not_maintenance_mode(self):
        self.s.backlogged = True
        self.s.pending = app.PendingCommand(15,1,True,11.)
        self.s.can_tick(10.)
        self.assertIs(self.s.bus, self.s)
        self.assertTrue(self.s.had_drive_data)
        self.assertFalse(app.Dashboard.canLeaveDashboard(self.s))
        self.assertIsNone(self.s.pending)
        self.assertFalse(self.s.data["parked"])

    def test_parked_only_beam_test_at_backend(self):
        with patch("app.time.monotonic", return_value=10.18):
            for gear,speed in [(0,1),(1,0),(2,0),(3,230)]:
                self.s.drive(speed,gear)
                self.s.control(2)
                self.assertIsNone(self.s.pending)
                self.assertIn("Park",self.s.feedback)

    def test_channel_ages_are_independent(self):
        self.s.drive()
        self.s.push(app.CLIMATE,bytes([34,20]),8.)
        with patch("app.time.monotonic", return_value=10.25):
            self.assertEqual(self.s.signalHealth(), dict(connected=True, interface="unit",
                drive=250,climate=2250,belts=-1))

    def test_preview_speed_cannot_leak_across_gears(self):
        self.s.previewInput("reset")
        self.s.previewGear("D")
        self.s.previewSpeed(330)
        self.assertEqual(self.s.data["speed"],300)
        for gear in "NRP":
            self.s.previewGear(gear)
            self.s.previewSpeed(90)
            self.assertEqual(self.s.data["speed"],0)
        self.s.previewGear("D")
        self.assertEqual(self.s.data["speed"],0)
        self.assertFalse(self.s.data["parked"])

    def test_preview_warning_controls_are_independent(self):
        self.s.previewInput("reset")
        for key in ("left","right","door","lowBeam","driver","passenger"):
            self.s.previewInput(key)
        self.assertEqual(self.s.belts,(1,2,1))
        self.assertFalse(self.s.data["left"])
        self.assertTrue(all(self.s.data[k] for k in ("right","door","lowBeam")))
        self.s.previewInput("passenger")
        self.assertEqual(self.s.belts,(1,2,2))
        self.s.previewInput("reset")
        self.assertEqual(self.s.belts,(2,2,2))
        self.assertTrue(self.s.data["parked"])
        self.assertFalse(any(self.s.data[k] for k in ("right","left","hazards","lowBeam","door")))

    def test_preview_climate_respects_persistence_and_reset(self):
        self.s.previewInput("reset")
        self.s.previewSensor("temperature",56)
        self.s.previewSensor("humidity",19)
        self.assertEqual(self.s.data["temperature"],50)
        self.assertFalse(self.s.temperature_alert.level)
        for self.s.clock in (11.5,13.):
            self.s.tick()
        self.assertEqual((self.s.temperature_alert.level,self.s.humidity_alert.level),("high","low"))
        self.s.previewInput("reset")
        self.assertFalse(self.s.temperature_alert.level or self.s.humidity_alert.level)

    def test_stale_sensors_expire_independently(self):
        for t in [6.,8.,10.]:
            self.s.push(app.CLIMATE,bytes([38,22]),t)
        self.s.push(app.BELTS,bytes([1,2,1]))
        self.s.can_tick(11.)
        self.assertEqual(self.s.belts,(0,0,0))
        self.assertEqual((self.s.temperature_alert.level,self.s.humidity_alert.level),("high","low"))
        self.s.can_tick(16.)
        self.assertEqual((self.s.data["temperature"],self.s.data["humidity"]),(-1,-1))
        self.assertEqual((self.s.temperature_alert.level,self.s.humidity_alert.level),("",""))


class TestAudio(unittest.TestCase):
    def test_chromium_app_only(self):
        for sep in (b" ",b"\0"):
            self.assertTrue(guidance_mix.spotify_window(b"chromium"+sep+b"--app=https://open.spotify.com/collection/tracks"))
        self.assertFalse(guidance_mix.spotify_window(b"chromium --app=https://open.spotify.com.example.net/"))
        self.assertFalse(guidance_mix.spotify_window(b"chromium --app=https://www.tiktok.com/"))

    def test_phone_excludes_speaker_and_incomplete_nodes(self):
        def node(info):
            return {"type":"PipeWire:Interface:Node","info":info}
        for profile,expected in [("a2dp-sink",False),("headset-head-unit",False),("headset-audio-gateway",True)]:
            info = {"state":"running","props":{"api.bluez5.profile":profile}}
            self.assertEqual(has_phone_audio([node(None),node(info)]),expected)
            info["state"]="idle"
            self.assertFalse(has_phone_audio([node(info)]))

    def test_ducking_restores_once_and_respects_user_changes(self):
        key=(61,89)
        owned={}
        with patch.object(guidance_mix,"streams") as streams, patch.object(guidance_mix,"gain") as gain:
            streams.return_value={key:(0.8,True)}
            guidance_mix.reconcile(owned,True)
            gain.assert_called_once_with(61,0.2)
            streams.return_value={key:(0.2,True)}
            guidance_mix.reconcile(owned,False)
            gain.assert_called_with(61,0.8)
            self.assertFalse(owned)
            owned[key]=0.8
            streams.return_value={key:(0.3,True)}
            guidance_mix.reconcile(owned,False)
            self.assertEqual(gain.call_count,2)
            self.assertFalse(owned)


if __name__ == "__main__":
    unittest.main()

