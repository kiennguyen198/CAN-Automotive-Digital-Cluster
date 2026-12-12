"""No network access. Validate the API contract, hour boundaries and cancellation."""
import json
import unittest
from unittest.mock import Mock, patch
from urllib.parse import urlsplit, parse_qs
import math

from PySide6.QtCore import QCoreApplication
from PySide6.QtNetwork import QNetworkReply
from arrival_weather import ArrivalWeather, parse_hourly, grid, url_for, MAX_BYTES, TTL

HOUR = 1_800_000_000


def payload(values=(0, 4, 72, 100, None), stamps=None):
    return json.dumps({"hourly": {
        "time": stamps if stamps is not None else [HOUR + i * 3600 for i in range(len(values))],
        "precipitation_probability": values
    }}).encode()


def stub(code=200):
    reply = Mock()
    reply.attribute.return_value = code
    reply.error.return_value = QNetworkReply.NoError
    reply.readAll.return_value = payload()
    return reply


class ArrivalWeatherTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QCoreApplication.instance() or QCoreApplication([])

    def setUp(self):
        self.service = ArrivalWeather()
        self.replies = [stub() for _ in range(8)]
        network = Mock()
        network.get.side_effect = self.replies
        self.service._network = network
        self.network = network
        self.clock = patch("arrival_weather.time.time", return_value=HOUR+111)
        self.clock.start()
        self.addCleanup(self.clock.stop)
        self.addCleanup(self.service.reset)

    def test_hour_is_the_interval_ending_at_provider_timestamp(self):
        rows = parse_hourly(payload(), HOUR)
        self.assertEqual(rows[0], dict(start=HOUR-3600, percent=0))
        def at(t):
            return next(r['percent'] for r in rows if r["start"] <= t < r["start"]+3600)
        self.assertEqual(at(HOUR-1),0)
        self.assertEqual(at(HOUR),4)
        self.assertEqual(at(HOUR+3599),4)
        self.assertEqual(at(HOUR+3600),72)
        self.assertIsNone(at(HOUR+3*3600))

    def test_temperature_daylight_and_rain_join_by_hour(self):
        data = json.loads(payload())
        h = data["hourly"]
        h.update(temperature_2m=[29.3, 26.6, 23, None, 20], is_day=[1, 0, 0, 0, 0],
                 weather_code=[2, 3, 61, 1, 0])
        rows = parse_hourly(json.dumps(data).encode(), HOUR)
        self.assertEqual(rows[1], dict(start=HOUR, temp=29, day=1, code=2, percent=4))
        self.assertEqual(rows[2], dict(start=HOUR+3600, temp=27, day=0, code=61, percent=72))
        self.assertEqual(rows[3]["code"], 1)
        self.assertIsNone(rows[4]["temp"])
        self.assertIsNone(rows[0]["temp"])
        self.assertIn("temperature_2m", parse_qs(urlsplit(url_for((10.85,106.8))).query)["hourly"][0])

    def test_optional_fields_fail_independently(self):
        data = json.loads(payload())
        data['hourly'].update(temperature_2m=[True, 1, 1, 1, 1], is_day=[3], weather_code=[100]*5)
        row = parse_hourly(json.dumps(data).encode(), HOUR)[1]
        self.assertEqual(row, dict(start=HOUR, temp=None, day=None, code=None, percent=4))

    def test_invalid_responses_hidden(self):
        bad = [b"not-json", b"[]", b"null", b"{}",
               b" "*(MAX_BYTES+1),payload((0, 0)),
               payload(stamps=[1,2,3,4,5]), payload(stamps=[HOUR]*5),
               payload(stamps=[HOUR]), payload((12,3,4,math.nan)),
               payload((12,3,4,False)), payload((1,2,3,"28")), payload((99,66,44,101))]
        for value in bad:
            with self.subTest(value=value[:96]), self.assertRaises(ValueError):
                parse_hourly(value,HOUR)
        with self.assertRaises(ValueError):
            parse_hourly(payload(),HOUR+10*3600)

    def test_area_only(self):
        point = grid(10.8505,106.772)
        self.assertEqual(point,(10.85,106.75))
        query = urlsplit(url_for(point))
        self.assertEqual((query.scheme,query.hostname),("https","api.open-meteo.com"))
        self.assertEqual(set(parse_qs(query.query)),{"latitude","longitude","hourly","timeformat","forecast_days","timezone"})
        self.assertNotIn("106.772",query.query)
        for lat,lon in [(91,108),(-100,0),(23,-181),(math.nan,4),(0,math.inf)]:
            self.service.request(lat,lon)
            self.assertEqual(self.service.state["status"],"unavailable")
        self.network.get.assert_not_called()

    def test_no_stale_response_after_shift_or_end(self):
        c = self.service
        self.assertEqual(c.state["status"],"idle")
        c.request(10.86,106.77)
        c.reset()
        self.replies[0].abort.assert_called_once()
        c._finish(self.replies[0],(10.85,106.75))
        self.assertEqual(c.state["status"],"idle")
        self.assertFalse(c._cache)

    def test_timeout_then_reordered_response(self):
        c = self.service
        with patch("arrival_weather.time.monotonic", side_effect=[10,20]):
            c.request(10,106)
            c._timeout()
            self.assertEqual(c.state["status"],"offline")
            c.request(11,107)
        c._finish(self.replies[0],(10,106))
        self.assertEqual(c.state["status"],"loading")
        c._finish(self.replies[1],(11,107))
        self.assertEqual(c.state["status"],"ready")
        self.assertEqual(set(c._cache),{(11,107)})

    def test_cached_area_expires(self):
        c = self.service
        with patch("arrival_weather.time.monotonic",side_effect=[100,101,110,101+TTL]):
            c.request(10.85,106.77)
            c._finish(self.replies[0],(10.85,106.75))
            c.reset()
            c.request(10.851,106.768)
            self.assertEqual(c.state["status"],"ready")
            c.request(10.85,106.77)
            self.assertEqual(c.state["status"],"loading")
        self.assertEqual(self.network.get.call_count,2)

    def test_throttle_failure_and_invalid_json(self):
        c = self.service
        with patch("arrival_weather.time.monotonic", side_effect=[10,10.2,15,20,25,30,35,40]):
            c.request(10,107)
            self.replies[0].attribute.return_value=429
            c._finish(self.replies[0],(10,107))
            self.assertEqual(c.state["status"],"limited")
            c.request(10,107)
            self.assertEqual(c.state["status"],"limited")
            c.request(11,107)
            self.replies[1].readAll.return_value=b'{}'
            c._finish(self.replies[1],(11,107))
            self.assertEqual(c.state["status"],"unavailable")
            for i in range(5):
                c.request(12+i,107)
            self.assertEqual(c.state["status"],"limited")
            self.assertEqual(self.network.get.call_count,6)
            self.assertFalse(c._cache)
