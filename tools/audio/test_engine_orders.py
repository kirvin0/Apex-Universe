"""Regression for leakage of non-rotating sounds into game engine assets."""
import unittest

import numpy as np
from scipy import signal

from engine_orders import RATE, render


class MotorIsolationTest(unittest.TestCase):
    def test_interrupted_foreground_tone_is_rejected(self):
        time = np.arange(2 * RATE) / RATE
        crank_cycle = 40
        firing_line = 160
        engine = .23*np.sin(2*np.pi*firing_line*time) + .09*np.sin(2*np.pi*320*time + .7)
        # A foreground source changes level several times across the microphone take.
        # Its line stays between engine orders even when louder than the motor.
        intruder = 697
        envelope = .55 + .45*np.cos(2*np.pi*3*time)
        mixed = engine + .40*envelope*np.sin(2*np.pi*intruder*time)
        pcm = render(mixed, np.full(len(time), firing_line), firing_line,
                     firing_line/crank_cycle, "power", "isolation-fixture", False)
        result = pcm.astype(float)/32768

        def relative_line_db(wave):
            hz, power = signal.periodogram(wave, RATE, window="hann")
            def line(f):
                return np.sum(power[np.abs(hz - f) < 5])
            return 10*np.log10(line(intruder)/line(firing_line))

        self.assertGreater(relative_line_db(mixed), -3)
        self.assertLess(relative_line_db(result), -25)
        self.assertGreater(np.sqrt(np.mean(result**2)), .15)
        self.assertLess(abs(result[-1] - result[0]), .03)


if __name__ == "__main__":
    unittest.main()
