"""The adult cow, 2.6 m at the shoulder. The shape is in elephant_body.py."""
import elephant_body

globals().update(elephant_body.make(
    "elephant", "African bush elephant, cow", scale=1.0, head_k=1.0, trunk_k=1.0, tusk_k=1.0, tusk_r=0.066,
    ear_k=1.0, leg_k=1.0, measures={"shoulder_height": 2.60, "body_length": 3.65, "ear_height": 1.45},
    strides={"walk": 1.6, "fast": 0.72}))
