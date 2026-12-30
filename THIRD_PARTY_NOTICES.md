# Third-Party Notices

Vela is licensed under the [Mozilla Public License 2.0](LICENSE). It incorporates or is inspired by the following third-party works, which keep their own licenses.

## Libraries

| Component | License | Source |
|---|---|---|
| GRDB.swift | MIT | https://github.com/groue/GRDB.swift |
| SQLite (the copy that ships with macOS, used through GRDB) | Public domain | https://www.sqlite.org/copyright.html |
| ZIPFoundation | MIT | https://github.com/weichsel/ZIPFoundation |
| Sparkle (the updater, shipped as Sparkle.framework in Vela.app) | MIT, with the licenses of the code it includes ([below](#sparkle)) | https://github.com/sparkle-project/Sparkle |
| Savage (the welcome screen's drawing, on screen and as SVG) | MIT | https://github.com/r3volution11/Savage |

### Sparkle

Vela.app includes Sparkle.framework, the updater, unmodified. Its license, with those of the code Sparkle includes (bsdiff, sais-lite, ed25519 and others), is reproduced here from Sparkle's `LICENSE`:

```text
Copyright (c) 2006-2013 Andy Matuschak.
Copyright (c) 2009-2013 Elgato Systems GmbH.
Copyright (c) 2011-2014 Kornel Lesiński.
Copyright (c) 2015-2017 Mayur Pawashe.
Copyright (c) 2014 C.W. Betts.
Copyright (c) 2014 Petroules Corporation.
Copyright (c) 2014 Big Nerd Ranch.
All rights reserved.

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

=================
EXTERNAL LICENSES
=================

bspatch.c and bsdiff.c, from bsdiff 4.3 <http://www.daemonology.net/bsdiff/>:

Copyright 2003-2005 Colin Percival
All rights reserved

Redistribution and use in source and binary forms, with or without
modification, are permitted providing that the following conditions
are met:
1. Redistributions of source code must retain the above copyright
   notice, this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions and the following disclaimer in the
   documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT,
STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING
IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.

--

sais.c and sais.h, from sais-lite (2010/08/07) <https://sites.google.com/site/yuta256/sais>:

The sais-lite copyright is as follows:

Copyright (c) 2008-2010 Yuta Mori All Rights Reserved.

Permission is hereby granted, free of charge, to any person
obtaining a copy of this software and associated documentation
files (the "Software"), to deal in the Software without
restriction, including without limitation the rights to use,
copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following
conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.

--

Portable C implementation of Ed25519, from https://github.com/orlp/ed25519

Copyright (c) 2015 Orson Peters <orsonpeters@gmail.com>

This software is provided 'as-is', without any express or implied warranty. In no event will the
authors be held liable for any damages arising from the use of this software.

Permission is granted to anyone to use this software for any purpose, including commercial
applications, and to alter it and redistribute it freely, subject to the following restrictions:

1. The origin of this software must not be misrepresented; you must not claim that you wrote the
   original software. If you use this software in a product, an acknowledgment in the product
   documentation would be appreciated but is not required.

2. Altered source versions must be plainly marked as such, and must not be misrepresented as
   being the original software.

3. This notice may not be removed or altered from any source distribution.

--

SUSignatureVerifier.m:

Copyright (c) 2011 Mark Hamlin.

All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted providing that the following conditions
are met:
1. Redistributions of source code must retain the above copyright
   notice, this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions and the following disclaimer in the
   documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT,
STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING
IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
```

## Themes

Several built-in themes port palettes from popular open-source editor themes. Others are original designs inspired by existing ones. Full attribution, with license details for each theme, is in [docs/THEME-CREDITS.md](docs/THEME-CREDITS.md).

- The **Oceanic, Darker, Palenight, Ocean, Deepforest, Volcano, Lighter and Sandy Beach** themes are original Vela themes *inspired by* the classic variants of the Material Theme, created by Mattia Astorino. Vela is not affiliated with or endorsed by Material Theme or Vira Software.
- The **Vela Graphite, Vela Paper and Vela Mist** themes are original designs.

## Data

The adult-site filter's built-in domain list (`Packages/VelaKit/Sources/VelaMedia/Resources/adult-domains.txt`) is derived from the `pornography-hosts` file in [Sinfonietta/hostfiles](https://github.com/Sinfonietta/hostfiles). `scripts/update-adult-domains.sh` regenerates it, and the file's header records the upstream commit it was built from. It is used under the MIT license:

```text
The MIT License (MIT)

Copyright (c) 2016 Sinfonietta

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## KLIPY's logos

Vela.app includes KLIPY's "Powered by KLIPY" logo, in white and in gray, and its "KLIPY" watermark (`Packages/VelaKit/Sources/VelaUI/Resources/KLIPY/`): KLIPY's own files from its brand assets for apps that use its API, unchanged. Vela for iPhone and iPad, which can't read SVG files, includes PNG pictures of the same files, drawn from them by `scripts/render-klipy-logos.swift` with nothing else changed. The GIF picker shows the logo under KLIPY's results, and KLIPY's GIFs in the conversation show the watermark, as KLIPY's attribution guidelines ask. The logos are KLIPY's trademarks. They are not covered by Vela's license (the Mozilla Public License), and using Vela's source doesn't give you any right to use them.

## Protocol references

Vela's IRC implementation follows the [Modern IRC Client Protocol](https://modern.ircdocs.horse) and the [IRCv3 specifications](https://ircv3.net/irc/).

## Screenshot media

The screenshots in `docs/screenshots/` and `website/public/screenshots/`, and the clips in `website/public/videos/`, come from Vela's demo mode (`Packages/VelaKit/Sources/VelaCore/DemoContent.swift`). Its pictures, GIFs, videos and link cards are bundled with the app (`Packages/VelaKit/Sources/VelaUI/Resources/DemoMedia`, listed in `DemoMedia.swift`), shown scaled down and sometimes cropped or blurred:

| Media | Credit | License |
|---|---|---|
| `barents-bloom.jpg`: Bloom in the Barents Sea (MODIS on Aqua, August 14, 2011) | NASA Earth Observatory; NASA image courtesy Jeff Schmaltz, MODIS Rapid Response Team at NASA GSFC, https://science.nasa.gov/earth/earth-observatory/bloom-in-the-barents-sea-51765/ | Public domain |
| `moon-phases.gif`: from Moon Phase and Libration, 2025 | NASA's Scientific Visualization Studio (visualizations by Ernie Wright), https://svs.gsfc.nasa.gov/5415/ | Public domain |
| `earth-day.gif`: a day of Earth, June 21, 2025 | NASA EPIC Team (EPIC, NASA's camera on NOAA's DSCOVR), https://epic.gsfc.nasa.gov/ | Public domain |
| `sun-filament.jpg`: Magnificent CME Erupts on the Sun - August 31 | NASA/GSFC/SDO, https://images.nasa.gov/details/GSFC_20171208_Archive_e001662 | Public domain |
| `aurora-st-lawrence.jpg`: A red and green aurora borealis above Canada's Gulf of St. Lawrence (ISS, January 4, 2025) | NASA, https://images.nasa.gov/details/iss072e451060 | Public domain |
| `rail-narrow.mp4`, `night-palettes.jpg`, `liftoff.gif`, `valley-morning.mp4`, `velairc-og-image.jpg` | Vela's own (its window, its welcome scene, and velairc.app's social card) | MPL 2.0, as Vela |

NASA's pictures are used as NASA's media guidelines allow (https://www.nasa.gov/nasa-brand-center/images-and-media/); NASA doesn't endorse Vela. The full credits are at https://velairc.app/help/license#screenshots.
