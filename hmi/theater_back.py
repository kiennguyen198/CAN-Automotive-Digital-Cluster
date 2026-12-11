"""Small Wayland touch target to return from the fullscreen Theater browser."""
import sys
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gtk, GLib, GtkLayerShell as Layer

CAPTION = sys.argv[1] if len(sys.argv) > 1 else "‹  Theater"

window = Gtk.Window()
window.set_visual(window.get_screen().get_rgba_visual())
Layer.init_for_window(window)
Layer.set_namespace(window, "ce437-theater-back")
Layer.set_layer(window, Layer.Layer.OVERLAY)
Layer.set_keyboard_mode(window, Layer.KeyboardMode.NONE)
Layer.set_anchor(window, Layer.Edge.LEFT, True)
Layer.set_exclusive_zone(window, -1)
stack = Gtk.Stack()
stack.set_homogeneous(False)
stack.set_transition_type(Gtk.StackTransitionType.SLIDE_RIGHT)
stack.set_transition_duration(140)
grip = Gtk.EventBox()
grip.set_size_request(22,104)
line = Gtk.Box()
line.set_name("handle")
line.set_size_request(5,58)
line.set_margin_start(3)
line.set_halign(Gtk.Align.START)
line.set_valign(Gtk.Align.CENTER)
grip.add(line)
stack.add_named(grip,"grip")
back = Gtk.Button()
back.set_size_request(44,104)
back.get_accessible().set_name("Back to Theater")
back.connect("clicked", lambda *_: Gtk.main_quit())
label = Gtk.Label(label=chr(0x2039))
label.set_size_request(26,46)
label.set_halign(Gtk.Align.START)
label.set_valign(Gtk.Align.CENTER)
back.add(label)
stack.add_named(back,"back")
def collapse():
    stack.set_visible_child_name("grip")
    window.resize(22,104)
    return False
def drag_update(gesture,dx,dy):
    if dx >= 20 and dx > abs(dy) and stack.get_visible_child_name()=="grip":
        stack.set_visible_child_name("back")
        GLib.timeout_add(3400,collapse)
drag = Gtk.GestureDrag.new(grip)
drag.connect("drag-update",drag_update)
style = Gtk.CssProvider()
style.load_from_data(b"""
#handle { background: rgba(238,242,247,0.8); border: 1px solid rgba(0,0,0,0.46); border-radius: 3px; }
window, button, eventbox, stack { background: transparent; padding: 0; margin: 0; border: none; box-shadow: none; }
label { color: white; font: 30px "DejaVu Sans"; background: rgba(17,22,31,0.81);
        border: 1px solid rgba(255,255,255,0.26); border-radius: 0 11px 11px 0; }
button:active label { background: #374453; }
""")
Gtk.StyleContext.add_provider_for_screen(window.get_screen(), style, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
window.add(stack)
window.show_all()
Gtk.main()
