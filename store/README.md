# App icon

- `app-icon-artwork.jpg`: the original artwork (the standing traveller).
- `play-store-icon-512.png`: the 512 x 512 icon to upload to Google Play.

The launcher icons in `android/app/src/main/res/mipmap-*` were cut from the
artwork with ImageMagick:

- `ic_launcher.png` (square icon): `-crop 500x500+290+125`, sizes 48/72/96/144/192.
- `ic_launcher_foreground.png` (adaptive icon, phones mask the edges):
  `-crop 740x740+170+5`, sizes 108/162/216/324/432, on the
  `ic_launcher_background` colour (#002639) in `values/colors.xml`.
