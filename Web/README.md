# Imogen on the web

The Mac game, running in a browser: both pictures, sound, saved progress, and keys or controller. The rules, screens,
effects, input and sound are the Mac game's own source, compiled to WebAssembly and drawn with WebGL 2. The download is about 5.3 MB.

```zsh
./web.sh build                      # puts the site in ~/Developer/Builds/Imogen-Web/site
./web.sh serve                      # plays it on this Mac
./web.sh test <pictures folder>     # plays it in a hidden, silent copy of Chrome
```

The tools and the page are shared by all the games and are in [BBCGameKit](https://github.com/Redbreva/BBCGameKit/tree/main/Web),
which must be cloned to `~/Developer/BBCGameKit` first. Its README says what else is needed, how to put the site on a web server, and
how the web version differs from the Mac's.

| File | What |
|---|---|
| `game.sh` | The game's name and artwork files, for the shared tools |
| `look.js` | The game's own shaders, translated from Metal |
| `Export.swift` | Hands the two layers of its artwork (the pictures, and which way each surface faces) to the shared exporter |
| `Join.swift` | What the page and the tests ask of the game |
| `test.mjs` | What the shared test needs to know about the game |

On the Mac `Cmd+S` and `Cmd+L` save and load a checkpoint. Here they do too, and so do `Ctrl+S` and `Ctrl+L`, for Windows and Linux.
`1` to `4` are Imogen's forms in play, and the function keys `F1` to `F4` on the title page and when paused.
