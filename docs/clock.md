# Col Clock: a picture as a dial

Settings, Col Clock, Add a Picture… puts a picture of yours under Col's hands. A photograph of a dial without hands works
best; a clock already cut out of its background (a PNG with clear corners) hangs on the wall as it is. Col keeps its own
copy, without the place or the date of the original, and nothing leaves the Mac.

A picture can also bring its own hands and its own night. That takes a few files in its folder.

## The folder

`~/Library/Application Support/Col/Clock` holds `clock.json`, the settings, and `Pictures/<id>/`, one folder for each
picture. The screen saver reads the same files.

| File | What it shows |
|---|---|
| `picture.heic` | The dial, or the whole scene, without hands |
| `picture-night.heic` | The same, in the dark |
| `hour.heic`, `minute.heic` | The hands, pointing at twelve, on a clear background |
| `weekday.heic`, `date.heic`, `month.heic`, `week.heic`, `leap.heic` | The hands of small dials, as on a perpetual calendar |
| `<hand>-night.heic` | A hand, in the dark |

Only `picture.heic` is needed. Every image is at the same scale, and the axis of a hand is the middle of its image.
PNG data works too, under the same names. Without a night of its own, a picture dims.

## Its place in clock.json

```json
{
  "face": "picture",
  "pictureID": "kitchen",
  "pictures": [
    {
      "id": "kitchen",
      "name": "Kitchen",
      "shape": "full",
      "dials": [{ "shows": "weekday", "x": -0.35, "y": 0 }]
    }
  ]
}
```

- `id`: the name of the folder: letters, digits and hyphens. `name` is what Settings shows.
- `shape`: `full` covers the screen, with the axis of the hands in the middle of the picture. `free` hangs a cut out clock
  on Col's wall, `round` keeps a circle of the picture, `cased` puts that circle in a steel case. Only `full` shows hands
  of its own; the others take Col's.
- `dials`: where the small hands turn, from the middle of the picture, in halves of its height, upwards for `y`. Sunday,
  the 31st, January, week 52 and the leap year stand at twelve, and the hands turn clockwise from there.
