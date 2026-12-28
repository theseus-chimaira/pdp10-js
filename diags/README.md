# DECsystem-10 (PDP-10 KI10) diagnostics in Javascript 


This folder contains advanced material for debugging a PDP-10 CPU. Please ignore it unless you plan to do some serious debugging!

These are Javascript diagnostics for the DECsystem-10 (PDP-10 KI10) emulator at: [https://skn.noip.me/pdp10/pdp10.html](https://skn.noip.me/pdp10/pdp10.html)

The sources for the KI10 KLAD diagnostics can be found at [http://pdp-10.trailing-edge.com/klad_sources/index.html](http://pdp-10.trailing-edge.com/klad_sources/index.html). Javascript versions were produced from the related .sav files using a python script.

The KI10 specific materials for the PDP-10 CPU diagnostics all have the prefix DBK and they are in order of increasingly complex testing. So the first and simplest is dbkaa.*

More advanced diagnostics also require that diamon and subrtn are loaded before execution. This is done by editing pdp10.html to include the desired javascript files.

The following historical upstream transcript predates KLDDT recovery.
It is not a current diagnostic acceptance result. The existing bounded
standalone runner in daimos-testkit reports exploratory results only.


```
Paul Nankervis - paulnank@hotmail.com

Boot> b dpa0
Press RETURN to continue loading BOOTS...

<CR>

KI603 (VM) 04-21-78
WHY RELOAD: sched
DATE: 13-dec-78
TIME: 1121

STARTUP OPTION: quick

%CONTROLLER RPA IS OFF-LINE

%CONTROLLER RPB IS OFF-LINE

%CONTROLLER DPB IS OFF-LINE

KI603 (VM) 11:21:10 CTY system 514

.LOGIN 1,2
JOB 1 KI603 (VM) CTY
Password: failsa
1121    13-Dec-78       Wed

.RUN DIAMON


* DIAMON [DDQDC] - DECSYSTEM DIAGNOSTIC MONITOR - VER 0.15 *

PROGRAM NOT FOUND - KLDDT. 

DIAMON CMD - DBKAA

PDP-10 KI10 BASIC INSTRUCTION DIAGNOSTIC (1) [DBKAA]

DIAMON CMD - DBKAB

PDP-10 KI10 BASIC INSTRUCTION DIAGNOSTIC (2) [DBKAB]

DIAMON CMD - DBKAC

PDP-10 KA10 BASIC INSTRUCTION DIAGNOSTIC (3) [DAKAC]

DIAMON CMD - DBKAD

PDP-10 KI10 BASIC INSTRUCTION DIAGNOSTIC (4) [DBKAD]

DIAMON CMD - DBKAE

PDP-10 KI10 BASIC INSTRUCTION DIAGNOSTIC (5) [DBKAE]

DIAMON CMD - DBKAF

PDP-10 KI10 BASIC INSTRUCTION DIAGNOSTIC (6) [DBKAF]

DIAMON CMD - DBKAG

PDP-10 KI10 BASIC INSTRUCTION DIAGNOSTIC (7) [DBKAG]

DIAMON CMD - DBKAH
?
?Illegal instruction at user PC 030707

.
```

## Recovered basic diagnostics

Original SAV binaries in `sav/` were retrieved from
https://pdp-10.trailing-edge.com/klad_sources/01/klad.sources/
Convert with `python3 diags/sav-to-js.py diags/sav/dbkaa.sav diags/DBKAA.js`
from the repository root. The five-byte core format and every loaded word
were checked against SIMH KI10 `load -c -s`. This validates conversion,
not diagnostic execution. DBKCB remains missing.

SHA-256 of archived binaries:

```text
5e9778443e55646491e52a894aa6998274d540dc8ea960adb76f3255c4556c43  dbkaa.sav
ee98cccf47b790a29897486816fd2d5e83dde3f66358c9b08eff345adc1b4095  dbkab.sav
3fddfa3ec81adffbe2067064ce45c06446ad2ba2d8e348bbde8f466075309cd0  dbkad.sav
5c523848410dc48bcd71c51293b7dcd179ef73a4de983cda544c5dafdeabd76e  dbkae.sav
a941a3cb684f59b6d5949e79ad0239b542fbb03f4321f254c28ada90b7b4b8bc  dbkaf.sav
3fc5d40e51cdb833ced6d20d9779d0300a1b1dcb3805b470e88b6c56a96b6db7  dbkag.sav
```

DBKAC was recovered from the Interim Computer Museum tape 400176.tu56
(10NOV4, 1972-03-16), via ftp://ftp.sdf.org/pub/icm/dectapes/pdp10/400176.tu56
using tendmp -x from https://github.com/larsbrinkhoff/pdp10-its-disassembler.
All 1772 loaded words and entry 004001 match SIMH.
SHA-256 dbkac.sav: cddd15719c0402634d08ec460e3e730bbdfd1d475b1697b414c48389e4061403

## KLDDT recovery

The original KLDDT.SAV is available from the same KLAD archive:
https://pdp-10.trailing-edge.com/klad_sources/01/klad.sources/klddt.sav

SHA-256 klddt.sav:
c3da91012bc10d23f63a8a1267cd1aee91ddc6edbd128aadcb9f42b242eab02c

All 3337 loaded words and entry 010000 match SIMH KI10 `load -c -s`.
KLDDT.js is the converted image, not a validated standalone startup sequence.
Under TOPS-10, the original KLAD BACKUP tape can restore DIAMON, SUBRTN,
KLDDT and DBK*.SAV to [1,2]. DIAMON 0.14 then reaches its command prompt
without the missing-KLDDT warning. The tape is available separately at
https://pdp-10.trailing-edge.com/tapes/klad_sources.tap.bz2 .
