"""Original, gentle tutorial loop using the demo's existing synthesis palette."""
from generate_demo_audio import music


if __name__ == "__main__":
    # D major / B minor, spacious flute phrases and warm plucked strings.
    # The circular echo renderer preserves tails across the loop seam.
    music("music_tutorial", 88,
          [(50, 54, 57), (47, 50, 54), (43, 47, 50), (45, 49, 52)],
          [[(0.5, 74, .8), (1.5, 78, .6), (2.5, 76, 1.0)],
           [(0, 73, .8), (1.5, 74, .6), (2.5, 78, 1.0)],
           [(0.5, 79, .8), (1.5, 78, .6), (2.5, 74, 1.1)],
           [(0, 76, .8), (1.5, 73, .6), (2.5, 74, 1.1)]], "night")
