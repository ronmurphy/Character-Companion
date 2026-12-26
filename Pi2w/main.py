# The Pico runs main.py by itself when it gets power: this starts the table display.
# To work on the Pico in Thonny, press Stop. To have nothing start by itself, delete main.py from the Pico.
import sys, time, machine

try:
    import display           # runs display.py, which goes on until the power goes
except SyntaxError:
    raise                    # a typing mistake in display.py: Thonny shows where
except Exception as e:       # anything else (Stop isn't one of these): start again
    sys.print_exception(e)
    print("Starting again in 10 seconds")
    time.sleep(10)
    machine.reset()
