"""A young calf, a third of its mother's height: a big head on a short neck, a short trunk, small ears, long legs
under a short body, no tusks yet. See elephant_body.py."""
import elephant_body

globals().update(elephant_body.make(
    "elephant_calf", "African bush elephant, calf", scale=0.316, head_k=1.25, trunk_k=0.65, tusk_k=0.0, tusk_r=0.04,
    ear_k=0.86, leg_k=1.09, measures={"shoulder_height": 0.87, "body_length": 1.09, "ear_height": 0.49},
    # short legs step quickly to keep up with the herd
    strides={"walk": 0.65, "fast": 0.30}, young=True))
