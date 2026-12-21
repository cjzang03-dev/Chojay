# App icon

- `app-icon-artwork.jpg`: the original artwork (the standing traveller).
- `app-icon-1024.png`: the finished icon, 1024 x 1024.
- `app-icon-adaptive-1024.png`: the same design with the traveller smaller,
  for Android adaptive icons (phones crop the outer edges to a circle or
  rounded shape, so the figure sits inside the central two thirds).
- `play-store-icon-512.png`: the 512 x 512 icon to upload to Google Play.

The traveller was cut out of the artwork and placed on a redrawn background
(yellow, white band, orange) standing on a navy summit. Launcher icons in
`android/app/src/main/res/mipmap-*` are these two files resized:
`ic_launcher.png` from app-icon-1024 (48 to 192 px) and
`ic_launcher_foreground.png` from app-icon-adaptive-1024 (108 to 432 px).
