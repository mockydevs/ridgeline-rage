"""The adult bull, a fifth taller than the cow: a broader forehead over deeper temples, a thicker root to
the trunk and heavier tusks, one worn shorter than the other. See elephant_body.py."""
import elephant_body

globals().update(elephant_body.make(
    "elephant_bull", "African bush elephant, bull", scale=1.2, head_k=1.08, trunk_k=0.895, tusk_k=1.30, tusk_r=0.112,
    ear_k=1.0, leg_k=1.0, measures={"shoulder_height": 3.12, "body_length": 4.45, "ear_height": 1.84},
    strides={"walk": 1.8, "fast": 0.8}, male=True))
