"""Touch return capsule above a preview app that owns its own Wayland surface."""
import math
import time

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
gi.require_version("Atk", "1.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Atk, GdkPixbuf, GLib, Gtk, GtkLayerShell as Layer


class ReturnIsland(Gtk.EventBox):
    def __init__(self, window):
        super().__init__()
        self.window = window
        self.progress = 0.0
        self.opened = False
        self.armed = False
        self.fold_id = self.frame_id = self.hold_id = 0
        self.get_accessible().set_role(Atk.Role.PUSH_BUTTON)
        self.set_visible_window(False)
        self.image = Gtk.Image()
        self.add(self.image)
        self.last_frame = None
        self.active_drag = False
        self.drag = Gtk.GestureDrag.new(self)
        self.drag.connect("drag-begin", self.begin)
        self.drag.connect("drag-update", self.move)
        self.drag.connect("drag-end", self.end)
        self.drag.connect("cancel", self.cancel)
        self.started_open = False

    def stop_motion(self):
        if self.hold_id:
            GLib.source_remove(self.hold_id)
            self.hold_id = 0
        if self.frame_id:
            self.remove_tick_callback(self.frame_id)
            self.frame_id = 0
        if self.fold_id:
            GLib.source_remove(self.fold_id)
            self.fold_id = 0

    def paint(self, progress):
        self.progress = progress
        frame = (round(progress * 100), self.armed)
        if frame == self.last_frame:
            return
        self.last_frame = frame
        p = progress
        w, h = 46 + 80*p, 15 + 29*p
        # Request only the visible edge target. Chromium receives touches immediately below it.
        iw, ih = max(48, math.ceil(w)), int(round(19 + 27*p))
        cx, cy = 14 + p, 2 + h/2
        length = 5 + 4*p
        tips = []
        for angle in (-41, 41):
            a = math.radians(angle)
            tips.append(f"{cx + length*math.cos(a):.2f} {cy + length*math.sin(a):.2f}")
        stroke = "#92e2df" if self.armed else "#68717b"
        caption = "Release" if self.armed else "Theater"
        opacity = max(0.0, (p-0.38)/0.62)
        svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{iw}" height="{ih}">
          <defs><linearGradient id="surface" x2="0" y2="1" gradientUnits="objectBoundingBox"><stop stop-color="#26292e"/><stop offset="1" stop-color="#0b0c10"/></linearGradient><clipPath id="face"><rect x="0" y="2" width="{w}" height="{h}" rx="{h/2}"/></clipPath></defs>
          <rect x=".5" y="2.5" width="{w-1}" height="{h-1}" rx="{(h-1)/2}"
                fill="url(#surface)" stroke="{stroke}"/>
          <path d="M {tips[0]} L {cx} {cy} L {tips[1]}" stroke="#eef3f8" stroke-width="2.4"
                stroke-linejoin="round" stroke-linecap="round" fill="none"/>
          <circle cx="31" cy="{cy}" r="2.5" fill="#92e2df" opacity="{1-p}"/>
          <text clip-path="url(#face)" x="36" y="16" font-family="sans-serif" font-size="11" fill="#92e2df" opacity="{opacity}">TikTok</text>
          <text clip-path="url(#face)" x="35" y="{cy+12}" font-family="sans-serif"
                font-size="16" font-weight="600" fill="white" opacity="{opacity}">{caption}</text>
        </svg>'''
        loader = GdkPixbuf.PixbufLoader.new_with_type("svg")
        loader.write(svg.encode())
        loader.close()
        self.image.set_from_pixbuf(loader.get_pixbuf())
        self.window.resize(iw, ih)

    def settle(self, opened, delay=3200):
        self.stop_motion()
        self.opened = opened
        self.armed = False
        self.get_accessible().set_name("Back to Theater")
        origin = self.progress
        target = float(opened)
        start = time.monotonic()

        def frame(widget, clock):
            t = min(1.0, (time.monotonic() - start) / (0.350 if opened else 0.300))
            ease = 1 - (1 - t)**3
            self.paint(origin + (target - origin) * ease)
            if t >= 1:
                self.frame_id = 0
                return False
            return True

        self.frame_id = self.add_tick_callback(frame)
        if opened:
            self.fold_id = GLib.timeout_add(delay, self.fold)

    def hold(self):
        self.hold_id = 0
        if self.active_drag and self.axis is None:
            self.held = True
            self.settle(True)
        return False

    def fold(self):
        if self.active_drag:
            return True
        self.fold_id = 0
        self.settle(False)
        return False

    def begin(self, gesture, x, y):
        self.stop_motion()
        self.active_drag = True
        self.start_progress = self.progress
        self.started_open = self.opened and self.progress > 0.72
        self.axis = None
        self.held = False
        self.hold_id = GLib.timeout_add(370, self.hold)
        self.armed = False

    def move(self, gesture, dx, dy):
        if not self.active_drag:
            return
        if self.axis is None and max(abs(dx), abs(dy)) >= 9:
            self.axis = "horizontal" if abs(dx) > 1.3 * abs(dy) else "vertical"
        if self.axis == "horizontal":
            self.armed = dx >= 100 and abs(dy) <= 38
            self.paint(max(0, min(1, self.start_progress + dx / 96)))

    def end(self, gesture, dx, dy):
        if not self.active_drag:
            return
        self.move(gesture, dx, dy)
        tap = self.axis is None and max(abs(dx), abs(dy)) < 9
        self.active_drag = False
        if self.armed or (tap and not self.held):
            Gtk.main_quit()
        else:
            self.settle(dy > -14 and (self.held or (self.axis == "horizontal" and dx >= 18)
                                      or (self.started_open and dx > -18)))

    def cancel(self, gesture, sequence):
        self.active_drag = False
        self.settle(self.started_open)

def main():
    window = Gtk.Window()
    window.set_visual(window.get_screen().get_rgba_visual())
    window.set_app_paintable(True)
    window.set_resizable(False)
    css = Gtk.CssProvider()
    css.load_from_data(b"window {background: transparent;}")
    Gtk.StyleContext.add_provider_for_screen(window.get_screen(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    Layer.init_for_window(window)
    Layer.set_namespace(window, "ce437-return-island")
    Layer.set_layer(window, Layer.Layer.OVERLAY)
    Layer.set_keyboard_mode(window, Layer.KeyboardMode.NONE)
    Layer.set_exclusive_zone(window, -1)
    for edge, margin in ((Layer.Edge.LEFT, 6), (Layer.Edge.TOP, 2)):
        Layer.set_anchor(window, edge, True)
        Layer.set_margin(window, edge, margin)
    island = ReturnIsland(window)
    window.add(island)
    window.show_all()
    island.paint(0)
    island.settle(True, 1550)
    Gtk.main()


if __name__ == "__main__":
    main()
