# TMDB

Movie and TV data and posters are supplied by The Movie Database.
This product uses the TMDB API but is not endorsed or certified by TMDB.

API documentation: https://developer.themoviedb.org/docs/getting-started
Attribution requirements: https://developer.themoviedb.org/docs/faq

The unmodified TMDB logo by Travis Bell is sourced from the Wikimedia Commons copy of the official TMDB blue_square_2 logo:
https://commons.wikimedia.org/wiki/File:Tmdb.new.logo.svg
Original: https://www.themoviedb.org/assets/2/v4/logos/v2/blue_square_2-d537fb228cf3ded904ef09b136fe3fec72548ebc1fea3fbbd1ad9e36364db38b.svg
License as recorded by Commons: CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/).
No changes made to the logo.


# libmpv / FFmpeg and codec dependencies

The app build compiles libmpv from the upstream revision pinned in `scripts/build-mpv.sh` and applies `scripts/mpv-macos-subtitle-upload.patch` for macOS OpenGL subtitle uploads. The source build can also link the Homebrew version of libmpv. The default mpv build is GPL-2.0-or-later. FFmpeg and other dependencies have their own licenses. The C bridge uses libmpv's ISC-licensed client API. The app copies installed dependency license files into Resources/ThirdParty and records bundled libraries in Resources/ThirdParty-libraries.json.

Sources and build instructions:
- https://github.com/mpv-player/mpv/tree/33b4c0511245924df90071f9302c4eb74b0282f8
- https://mpv.io/manual/stable/
- https://ffmpeg.org/download.html
- https://github.com/Homebrew/homebrew-core/tree/HEAD/Formula

The GitHub release page provides the source for Velun at the release tag. A bundled binary release also needs the corresponding source and build material for the exact third-party versions it ships, including the applicable license notices.
