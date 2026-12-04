## Player sprite sheet (`player_1.png`): full breakdown, using the top-left frame as the color reference

**This upload is byte-for-byte the same file as the first one.** Both have the identical MD5 hash, file size and pixel counts, so the colors on disk haven't changed yet. That is fine, because I treated the top-left frame as the finished reference, as you asked, and judged everything else against it. I also fixed a few things I got wrong the first time (marked **Correction**).

### File data

- **Format:** PNG, RGBA, 8 bits per channel (32-bit color)

- **Canvas:** 256 × 512 px, a 1:2 ratio, 131,072 pixels

- **File size:** 15,148 bytes (about 14.8 KB)

- **Color profile:** sRGB chunk present

- **Background:** fully transparent

- **Alpha:** strictly 1-bit (only 0 or 255), with no anti-aliasing or soft edges

- **Coverage:** 38,042 opaque pixels (29.0%) and 93,030 transparent (71.0%)

- **Unique colors:** 35 opaque, plus transparent. Of those, 23 belong to the finished reference frame and 12 are leftovers from the unfinished frames.

### Grid layout

- **Cells:** 64 × 64 px (4,096 px each), in a grid of **4 columns × 8 rows = 32 frames**

- **Pivot:** bottom-center. Feet touch the bottom row of the cell (y = 63) and there are about 14 px of empty space above the head.

- **Exact opaque bounds across the sheet:** x 14–241, y 14–511

- **Character size per frame:** 28–35 px wide and 47–50 px tall

- **Correction:** I said before that one frame was 42 px wide. That was a leftover from measuring whole columns across all rows, not a single frame. Per-frame widths are 28–35 px.

- **Opaque pixels per frame:** 1,113 to 1,263 (about 27–31% of each cell)

#### Reference frame (row 1, column 1)

- **Bounding box inside the cell:** x 15–47, y 14–63, which is **33 × 50 px**

- **Opaque pixels:** 1,237 (30.2% of the cell)

- **Row 1 bounding boxes:** all four frames are 33 px wide. Frames 1–2 are 50 px tall and frames 3–4 are 49 px tall, so there is a **1 px up/down bob** across the row.

### Perspective and style

- **Perspective:** 3/4 top-down (Zelda / Pokémon / RPG Maker style). You see the top of the head plus the face and torso.

- **Style:** 16-bit-era RPG pixel art, chibi proportions with the head about 40% of the height

- **Outlines:** no solid black outline. The shape comes from dark shading (selout style).

- **Lighting:** from the top-front, with hair highlights on top and shadow under the chin

### Reference palette (top-left frame, 23 colors)

| Role (my read)                      | Hex       | Pixels |
| ----------------------------------- | --------- | ------ |
| Clothing, main navy                 | `#303A4C` | 224    |
| Skin, main                          | `#DFB39E` | 185    |
| Clothing, dark navy                 | `#282C3C` | 183    |
| Hair, main                          | `#58322D` | 132    |
| Hair, deep shadow                   | `#311D1B` | 82     |
| Hair, shadow                        | `#4A2A26` | 65     |
| Hair, warm highlight                | `#643A35` | 63     |
| Hair, dark                          | `#402521` | 59     |
| Near-black (shoes / deepest shadow) | `#171819` | 41     |
| Clothing, darkest navy              | `#1E2432` | 31     |
| Clothing, mid navy                  | `#2C3141` | 30     |
| Skin, shadow                        | `#A37F72` | 26     |
| Near-black, warm                    | `#171516` | 22     |
| Eyebrows (dark brown)               | `#362B21` | 22     |
| Skin, deep shade                    | `#74574A` | 20     |
| Hair, gray-brown                    | `#473732` | 14     |
| Skin, mid shade                     | `#C79B8B` | 12     |
| Mouth (pink-red)                    | `#E6AC98` | 7      |
| Skin, lightest highlight            | `#E9B5A3` | 5      |
| Eye whites                          | `#FFFFFF` | 4      |
| Iris (brown)                        | `#4C3D2E` | 4      |
| Pupils (black)                      | `#000000` | 4      |
| Hair, gray accent                   | `#583C3E` | 2      |

#### How far along each frame is

This counts the pixels in each frame whose color is not in the reference palette.

| Row | Frame 1 | Frame 2 | Frame 3 | Frame 4 |
| --- | ------- | ------- | ------- | ------- |
| 1   | **0**   | 2       | 37      | 227     |
| 2   | 33      | 48      | 59      | 555     |
| 3   | 464     | 468     | 464     | 464     |
| 4   | 364     | 369     | 364     | 360     |
| 5   | 354     | 350     | 354     | 350     |
| 6   | 421     | 411     | 390     | 416     |
| 7   | 440     | 453     | 440     | 453     |
| 8   | 421     | 411     | 390     | 421     |

The top-left frame is a perfect match at 0 off-reference pixels. Row 1, frames 2–3, are almost there. Row 2 is close, except frame 4, which carries the green accent. Rows 3 to 8 are the old-palette frames that still need recoloring (roughly a third of their pixels).

### The character

- **Hair:** short brown, side-swept fringe

- **Skin:** light peach

- **Clothes:** a dark navy top and trousers in 4 close navy shades

- **Eyes:** brown irises with a white highlight pixel on one side

- **Hands:** skin-colored, visible at the sides for the arm swing

- **Green item:** the green seen in some frames is part of the unfinished palette, so I'm not counting it as part of the final design.

### Row layout

**Correction:** I said before that the sheet wasn't a standard 4-direction layout. It is. Rows 2 and 4 have matching pixel counts and mirrored bounding boxes (x 16–45 versus 18–47, which add up to 63). Rows 6 and 8 match in the same way (x 14–41 versus 22–49).

| Rows  | Set           | Direction              |
| ----- | ------------- | ---------------------- |
| 1 / 5 | Set A / Set B | Down (front)           |
| 2 / 6 | Set A / Set B | Left                   |
| 3 / 7 | Set A / Set B | Up (back)              |
| 4 / 8 | Set A / Set B | Right (mirror of left) |

- **Set A (rows 1–4):** the bob in row 1 is only 1 px, so this looks like an idle or walk set with small movement.

- **Set B (rows 5–8):** a bigger leaning pose in rows 6 and 8, probably a run or a stronger walk.

- **Alternating frames:** rows 5 and 7 have frames 1 and 3 identical in pixel count, and frames 2 and 4 identical. That points to a 2-step cycle, left foot then right foot.

### Godot setup

- **Sprite2D:** Hframes = 4, Vframes = 8

- **Filter:** Nearest

- **Offset:** y = -32 puts the feet at the node origin

- **Rows 4 and 8** are mirrors of rows 2 and 6, so you can skip them and use `flip_h` on the left-facing animations instead. This saves half the work when you finish the colors.

- **Collision:** a small capsule or rectangle around the feet, about 20 × 12 px
