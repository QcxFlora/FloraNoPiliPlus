# Phone icon generator

`recolor_phone_icons.py` builds the light Flora launcher icons used by the
standalone phone pairing app.

`phone.yml` removes the `flutter create` `mipmap-*` directories and copies
`phone/assets/icon/res/` into the generated Android project, so that directory
is the single source of truth for the phone launcher resources.

The production TV icon is the dark `#4A1D2E` plate with the light pink
`#FFD9E4` 「の」. The phone uses the same mark with the colours swapped:
`#FFD9E4` plate and `#4A1D2E` glyph. The script reads the read-only TV PNGs in
`android/app/src/main/res/mipmap-{mdpi..xxxhdpi}/`, preserves their exact
anti-aliased glyph coverage and alpha mask (no redrawing), and writes:

- `phone/assets/icon/res/mipmap-{mdpi..xxxhdpi}/ic_launcher.png` (legacy fallback)
- `phone/assets/icon/res/mipmap-{mdpi..xxxhdpi}/ic_launcher_fg.png` (adaptive foreground)
- `phone/assets/icon/res/mipmap-anydpi-v26/ic_launcher.xml` is kept as-is
  (`@color/ic_launcher_background` + `@mipmap/ic_launcher_fg`)
- `phone/assets/icon/res/values/colors.xml` (`#FFFFD9E4` background, `#FF4A1D2E` foreground)
- `phone/assets/icon/playstore.png` (recoloured from `android/app/src/main/res/drawable-xxxhdpi/splash.png`)

Run from the repository root:

```bash
python phone/tools/recolor_phone_icons.py
python phone/tools/recolor_phone_icons.py --check
```

Requires Python 3 and Pillow. `--check` compares RGBA pixels and XML without
writing. Run the generator after updating the shared TV artwork.
