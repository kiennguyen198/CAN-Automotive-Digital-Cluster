"""On-demand hourly forecasts for a parked V2 preview. No GPS traces or persistent storage."""
import json
import math
import time
from urllib.parse import urlencode

from PySide6.QtCore import QObject, Property, QTimer, QUrl, Signal, Slot
from PySide6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest


TTL = 15 * 60
MAX_BYTES = 48 * 1024
ENDPOINT = "https://api.open-meteo.com/v1/forecast"


def grid(latitude, longitude):
    if not (-90 <= latitude <= 90 and -180 <= longitude <= 180):
        raise ValueError("Invalid destination")
    # ~5 km spacing in southern Vietnam. Never include the vehicle or route.
    return round(latitude * 20) / 20, round(longitude * 20) / 20


def url_for(cell):
    latitude, longitude = cell
    return ENDPOINT + "?" + urlencode({
        "latitude": f"{latitude:.2f}", "longitude": f"{longitude:.2f}",
        "hourly": "precipitation_probability,temperature_2m,weather_code,is_day", "timeformat": "unixtime",
        "timezone": "GMT", "forecast_days": 4,
    })


def parse_hourly(payload, now):
    """Pair interval-end rain with the temperature and daylight at its start."""
    if not 0 < len(payload) <= MAX_BYTES:
        raise ValueError("Bad response size")
    response = json.loads(payload)
    if not isinstance(response, dict) or not isinstance(response.get("hourly"), dict):
        raise ValueError("No forecast")
    series = response["hourly"]
    stamps, rain = series.get("time"), series.get("precipitation_probability")
    if not isinstance(stamps, list) or not isinstance(rain, list) or len(stamps) != len(rain):
        raise ValueError("Invalid series")
    if not 4 <= len(stamps) <= 120:
        raise ValueError("Invalid length")
    def sample(key, index, low, high, integral=False):
        values = series.get(key)
        if not isinstance(values, list) or len(values) != len(stamps) or index < 0:
            return None
        value = values[index]
        if type(value) not in (int, float) or not low <= value <= high:
            return None
        if integral and value != int(value):
            return None
        return round(value)

    rows = []
    for index, (stamp, value) in enumerate(zip(stamps, rain)):
        if type(stamp) is not int or stamp % 3600 or (index and stamp - stamps[index - 1] != 3600):
            raise ValueError("Invalid intervals")
        if value is not None and (type(value) not in (int, float) or not math.isfinite(value) or not 0 <= value <= 100):
            raise ValueError("Invalid probability")
        row = {"start": stamp - 3600, "percent": None if value is None else round(value)}
        if any(k in series for k in ("temperature_2m", "weather_code", "is_day")):
            # WMO clouds and fog are instantaneous, precipitation uses the
            # preceding hour. A shower that ended earlier must not repeat.
            start_code = sample("weather_code", index - 1, 0, 99, True)
            end_code = sample("weather_code", index, 0, 99, True)
            code = end_code if end_code is not None and end_code >= 51 else (
                start_code if start_code is not None and start_code < 51 else end_code)
            row.update(temp=sample("temperature_2m", index - 1, -100, 70),
                       day=sample("is_day", index - 1, 0, 1, True), code=code)
        rows.append(row)
    if not rows[0]["start"] <= now < rows[-1]["start"] + 3600:
        raise ValueError("Outdated forecast")
    return rows


class ArrivalWeather(QObject):
    """A single cancellable Qt request. Neither the CAN process nor V1 creates this class."""
    changed = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._network = None
        self._active = None
        self._cache = {}
        self._attempts = []
        self._deadline = QTimer(self, interval=6500, singleShot=True)
        self._deadline.timeout.connect(self._timeout)
        self._state = {"status": "idle"}

    @Property("QVariantMap", notify=changed)
    def state(self):
        return self._state

    def _show(self, status, **data):
        self._state = {"status": status, **data}
        self.changed.emit()

    def _detach(self):
        self._deadline.stop()
        reply, self._active = self._active, None
        if reply is not None:
            if reply.isRunning():
                reply.abort()
            reply.deleteLater()

    @Slot()
    def reset(self):
        self._detach()
        if self._state["status"] != "idle":
            self._show("idle")

    def _timeout(self):
        self._detach()
        self._show("offline")

    @Slot(float, float)
    def request(self, latitude, longitude):
        self._detach()
        try:
            cell = grid(latitude, longitude)
        except ValueError:
            self._show("unavailable")
            return
        tick = time.monotonic()
        self._cache = {k: v for k, v in self._cache.items() if tick - v[0] < TTL and 0 <= time.time() - v[1] < TTL}
        if cell in self._cache:
            _, stamp, rows = self._cache[cell]
            self._show("ready", fetched=stamp, rows=rows)
            return
        self._attempts = [t for t in self._attempts if tick - t < 60]
        if len(self._attempts) >= 6 or (self._attempts and tick - self._attempts[-1] < 1):
            self._show("limited")
            return
        self._attempts.append(tick)
        if self._network is None:
            self._network = QNetworkAccessManager(self)
        request = QNetworkRequest(QUrl(url_for(cell)))
        request.setAttribute(QNetworkRequest.RedirectPolicyAttribute, QNetworkRequest.ManualRedirectPolicy)
        request.setTransferTimeout(6000)
        reply = self._network.get(request)
        self._active = reply
        reply.setReadBufferSize(MAX_BYTES + 1)
        reply.finished.connect(lambda: self._finish(reply, cell))
        self._deadline.start()
        self._show("loading")

    def _finish(self, reply, cell):
        if reply is not self._active:
            return
        self._active = None
        self._deadline.stop()
        reply.deleteLater()
        status = reply.attribute(QNetworkRequest.HttpStatusCodeAttribute)
        if reply.error() != QNetworkReply.NoError or status != 200:
            self._show("limited" if status == 429 else "offline")
            return
        stamp = int(time.time())
        try:
            rows = parse_hourly(bytes(reply.readAll()), stamp)
        except (ValueError, OverflowError, RecursionError):
            self._show("unavailable")
            return
        if len(self._cache) >= 8:
            del self._cache[next(iter(self._cache))]
        self._cache[cell] = (time.monotonic(), stamp, rows)
        self._show("ready", fetched=stamp, rows=rows)
