"""屏幕识别和轨迹预测的确定性回归，无需实际显示器。"""
import unittest

from PIL import Image, ImageDraw
from verify_linux_playtest import loadout_ready, predict_shot


class LoadoutReadinessTests(unittest.TestCase):
    def test_requires_title_and_action_across_backgrounds(self):
        for background in ((23, 33, 43), (32, 45, 55)):
            for title, action in ((False, False), (True, False), (False, True), (True, True)):
                with self.subTest(background=background, title=title, action=action):
                    image = Image.new("RGB", (1280, 720), background)
                    draw = ImageDraw.Draw(image)
                    if title:
                        draw.text((42, 100), "Configure your vector driver", fill=(222, 229, 223))
                    if action:
                        draw.text((1040, 649), "ENTER LABORATORY", fill=(101, 218, 206))
                    self.assertEqual(loadout_ready(image), title and action)


class ShotPredictionTests(unittest.TestCase):
    def test_predicts_motion_and_capture_age(self):
        self.assertEqual(
            predict_shot((970, 480, 1.0), (960, 483, 1.03), 1.036, 0.024),
            (950, 486),
        )

    def test_static_and_reverse_candidates_rejected(self):
        for point in ((970, 480, 1.03), (980, 483, 1.03), (960, 475, 1.03)):
            with self.subTest(point=point):
                self.assertIsNone(predict_shot((970, 480, 1.0), point, 1.035, 0.024))

    def test_stale_and_invalid_timestamps_rejected(self):
        for current, now in (((960, 483, 1.0), 1.01),
                             ((960, 483, 1.2), 1.21),
                             ((960, 483, 1.03), 1.09),
                             ((960, 483, 1.03), 1.02)):
            with self.subTest(current=current, now=now):
                self.assertIsNone(predict_shot((970, 480, 1.0), current, now, 0.024))

    def test_impossible_speed_and_outside_aim_rejected(self):
        self.assertIsNone(predict_shot((970, 480, 1.0), (900, 483, 1.03), 1.035, 0.024))
        self.assertIsNone(predict_shot((740, 540, 1.0), (730, 543, 1.03), 1.04, 0.036))
        self.assertIsNone(predict_shot((970, 480, 1.0), (960, 483, 1.03), 1.035, 0.100))


if __name__ == "__main__":
    unittest.main()
