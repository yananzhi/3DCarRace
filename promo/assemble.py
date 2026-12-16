"""Builds the Dusk Ridge promo film from the captured Movie Maker clips.

Stage 1  per-segment intermediates (overlays, fades) -> promo/build/clips/*.mp4
Stage 2  concat + audio mix (music bed ducked under Chinese VO) -> final MP4

Run from the repository root:  python promo/assemble.py [stage1|stage2|all]
"""

import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(ROOT)
BUILD = os.path.join(ROOT, "build")
CLIPS = os.path.join(BUILD, "clips")
OVER = os.path.join(BUILD, "overlays")
VO = os.path.join(BUILD, "vo")
TMP = os.environ.get("PROMO_CLIPS", "C:/Users/HONOR/AppData/Local/Temp/opencode/promo_clips")
MUSIC = os.path.join(REPO, "game", "audio", "music")

FINAL = os.path.join(ROOT, "DuskRidge_Promo_1080p.mp4")
FF = "ffmpeg"
FPS = 30

# Showcase order: the five original studio cars, then the four added in the
# full-roster cut (muscle car, Reiz, U9X, APC).
CARS = [
    "luce_spider", "lamborghini_countach", "porsche_911",
    "nissan_gtr_nismo", "toyota_ae86",
    "ford_mustang_boss_429", "toyota_reiz", "yangwang_u9x", "bastion_apc",
]

# Frame counts of each segment at 30 fps --------------------------------------
INTRO_F, CAR_F, SUNSET_F, COAST_F, END_F = 162, 288, 930, 751, 317
TOTAL_F = INTRO_F + len(CARS) * CAR_F + SUNSET_F + COAST_F + END_F
INTRO, CAR = INTRO_F / FPS, CAR_F / FPS   # 5.4 s, 9.6 s
SUNSET, COAST, END = SUNSET_F / FPS, COAST_F / FPS, END_F / FPS
TOTAL = TOTAL_F / FPS                     # 158.4 s

# Absolute timeline (seconds)
T_INTRO = 0.0
T_CARS = T_INTRO + INTRO                  # 5.4
T_SUNSET = T_CARS + len(CARS) * CAR       # 91.8
T_COAST = T_SUNSET + SUNSET               # 122.8
T_END = T_COAST + COAST                   # 147.8333
T_TOTAL = T_END + END                     # 158.4

# Voice-over start times (each fits inside its own segment).
VO_AT = [
    ("title", 0.70),
    ("luce", 6.00),
    ("countach", 15.60),
    ("porsche", 25.20),
    ("gtr", 34.80),
    ("ae86", 44.40),
    ("mustang", 54.00),
    ("reiz", 63.60),
    ("u9x", 73.20),
    ("bastion", 82.40),
    ("lineup", 90.55),
    ("sunset", 94.85),
    ("coast", 123.40),
    ("push", 141.20),
    ("end1", 148.70),
    ("end2", 153.00),
]


def run(cmd, quiet=True):
    print(">>", " ".join(str(c) for c in cmd[:8]), "..." if len(cmd) > 8 else "")
    res = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if res.returncode != 0:
        print(res.stdout[-4000:])
        print(res.stderr[-4000:])
        raise SystemExit("ffmpeg failed")
    return res


def enc_args():
    return ["-c:v", "libx264", "-preset", "veryfast", "-crf", "14",
            "-pix_fmt", "yuv420p", "-r", str(FPS), "-an"]


def overlay_alpha(st_in, d_in, st_out, d_out):
    return ("format=rgba,fade=t=in:st=%.3f:d=%.3f:alpha=1,"
            "fade=t=out:st=%.3f:d=%.3f:alpha=1" % (st_in, d_in, st_out, d_out))


def stage1():
    os.makedirs(CLIPS, exist_ok=True)
    os.makedirs(BUILD, exist_ok=True)

    # --- intro: darkened studio shot behind the title card ------------------
    bg = ("eq=brightness=-0.20:saturation=0.72:contrast=1.06,gblur=sigma=3.2,"
          "tpad=stop_mode=clone:stop_duration=3")
    vf = (
        "[0:v]%s[b];"
        "[1:v]%s[t];"
        "[b][t]overlay=0:0,fade=t=in:st=0:d=0.55,fade=t=out:st=%.3f:d=0.45,"
        "format=yuv420p[v]" % (bg, overlay_alpha(0.35, 0.6, 4.25, 0.65), INTRO - 0.47)
    )
    run([FF, "-y", "-v", "error", "-ss", "%.4f" % ((16 + 48) / FPS),
         "-t", "%.4f" % INTRO, "-i", os.path.join(TMP, "show_luce_spider.avi"),
         "-loop", "1", "-framerate", str(FPS), "-i", os.path.join(OVER, "title.png"),
         "-filter_complex", vf, "-map", "[v]", "-frames:v", str(INTRO_F)]
        + enc_args() + [os.path.join(CLIPS, "c00_intro.mp4")])

    # --- nine turntable showcases (full 360 deg each) ------------------------
    for i, car in enumerate(CARS):
        name = "c%02d_%s.mp4" % (i + 1, car)
        vf = (
            "[0:v]fade=t=in:st=0:d=0.20,fade=t=out:st=%.3f:d=0.20[b];"
            "[1:v]%s[t];"
            "[b][t]overlay=0:0,format=yuv420p[v]" % (CAR - 0.21, overlay_alpha(0.55, 0.45, 8.75, 0.45))
        )
        run([FF, "-y", "-v", "error", "-ss", "%.4f" % (16 / FPS),
             "-t", "%.4f" % CAR, "-i", os.path.join(TMP, "show_%s.avi" % car),
             "-loop", "1", "-framerate", str(FPS), "-i", os.path.join(OVER, "car_%d.png" % (i + 1)),
             "-filter_complex", vf, "-map", "[v]", "-frames:v", str(CAR_F)]
            + enc_args() + [os.path.join(CLIPS, name)])

    # --- race 01 sunset ------------------------------------------------------
    vf = (
        "[0:v]fade=t=in:st=0:d=0.20,fade=t=out:st=%.3f:d=0.20[b];"
        "[1:v]%s[t];"
        "[b][t]overlay=0:0,format=yuv420p[v]" % (SUNSET - 0.21, overlay_alpha(0.25, 0.40, 3.05, 0.45))
    )
    run([FF, "-y", "-v", "error", "-ss", "%.4f" % (33 / FPS),
         "-t", "%.4f" % SUNSET, "-i", os.path.join(TMP, "final_sunset.avi"),
         "-loop", "1", "-framerate", str(FPS), "-i", os.path.join(OVER, "sec_sunset.png"),
         "-filter_complex", vf, "-map", "[v]", "-frames:v", str(SUNSET_F)]
        + enc_args() + [os.path.join(CLIPS, "c10_sunset.mp4")])

    # --- race 02 coast -------------------------------------------------------
    vf = (
        "[0:v]fade=t=in:st=0:d=0.20,fade=t=out:st=%.3f:d=0.20[b];"
        "[1:v]%s[t];"
        "[b][t]overlay=0:0,format=yuv420p[v]" % (COAST - 0.21, overlay_alpha(0.25, 0.40, 3.05, 0.45))
    )
    run([FF, "-y", "-v", "error", "-ss", "%.4f" % (37 / FPS),
         "-t", "%.4f" % COAST, "-i", os.path.join(TMP, "final_coast.avi"),
         "-loop", "1", "-framerate", str(FPS), "-i", os.path.join(OVER, "sec_coast.png"),
         "-filter_complex", vf, "-map", "[v]", "-frames:v", str(COAST_F)]
        + enc_args() + [os.path.join(CLIPS, "c11_coast.mp4")])

    # --- end card ------------------------------------------------------------
    run([FF, "-y", "-v", "error", "-loop", "1", "-framerate", str(FPS),
         "-t", "%.4f" % END, "-i", os.path.join(OVER, "end.png"),
         "-vf", "fade=t=in:st=0:d=0.35,fade=t=out:st=%.3f:d=1.10,format=yuv420p" % (END - 1.12),
         "-frames:v", str(END_F)] + enc_args() + [os.path.join(CLIPS, "c12_end.mp4")])


def stage2():
    order = ["c00_intro.mp4"]
    order += ["c%02d_%s.mp4" % (i + 1, car) for i, car in enumerate(CARS)]
    order += ["c10_sunset.mp4", "c11_coast.mp4", "c12_end.mp4"]
    listing = os.path.join(CLIPS, "concat.txt")
    with open(listing, "w", encoding="utf-8") as fh:
        for name in order:
            fh.write("file '%s'\n" % os.path.join(CLIPS, name).replace("\\", "/"))

    cmd = [FF, "-y", "-v", "error", "-stats",
           "-f", "concat", "-safe", "0", "-i", listing,
           "-i", os.path.join(MUSIC, "twilight_ridge.ogg"),
           "-i", os.path.join(MUSIC, "harbor_city.ogg")]
    for key, _ in VO_AT:
        cmd += ["-i", os.path.join(VO, key + ".mp3")]

    fmt = "aresample=48000,aformat=channel_layouts=stereo"
    fc = []
    # Music bed. twilight_ridge (51.9 s) carries the intro and the first
    # showcase cars; harbor_city fades in over the AE86 slot and carries the
    # rest of the showcase plus both races. It is 57.4 s long, so a second
    # overlapping pass (starting at 104.5 s) keeps the bed running to the end.
    fc.append("[1:a]%s,atrim=0:52,asetpts=PTS-STARTPTS,volume=0.44,"
              "afade=t=in:st=0:d=1.8,afade=t=out:st=48.8:d=3.0[m1]" % fmt)
    fc.append("[2:a]%s,asplit=2[h1][h2]" % fmt)
    fc.append("[h1]atrim=0:57.36,asetpts=PTS-STARTPTS,volume=0.42,"
              "afade=t=in:st=0:d=3.0,afade=t=out:st=53.5:d=3.86,"
              "adelay=49500|49500[m2a]")
    fc.append("[h2]atrim=0:57.36,asetpts=PTS-STARTPTS,volume=0.42,"
              "afade=t=in:st=0:d=3.0,adelay=104500|104500[m2b]")
    fc.append("[m1][m2a][m2b]amix=inputs=3:duration=longest:normalize=0,"
              "atrim=0:%.3f,afade=t=out:st=%.3f:d=2.6[bed]" % (TOTAL, TOTAL - 2.6))
    vo_labels = []
    for i, (key, at) in enumerate(VO_AT):
        idx = 3 + i
        ms = int(round(at * 1000))
        fc.append("[%d:a]%s,volume=1.75,adelay=%d|%d[v%d]" % (idx, fmt, ms, ms, i))
        vo_labels.append("[v%d]" % i)
    # sidechaincompress ends with whichever input is shorter, so the key is
    # padded/trimmed to the full programme length as well.
    fc.append("%samix=inputs=%d:duration=longest:normalize=0,asplit=2[vo][voKeyRaw]"
              % ("".join(vo_labels), len(vo_labels)))
    fc.append("[voKeyRaw]apad,atrim=0:%.3f[voKey]" % TOTAL)
    fc.append("[bed][voKey]sidechaincompress=threshold=0.03:ratio=8:attack=25:release=380:makeup=1[duck]")
    fc.append("[duck][vo]amix=inputs=2:duration=longest:normalize=0,atrim=0:%.3f,"
              "loudnorm=I=-14:TP=-1.0:LRA=9:print_format=summary[aout]" % TOTAL)
    graph = ";".join(fc)

    # The captured Movie Maker clips are full-range MJPEG (yuvj420p, BT.601).
    # Convert to standard limited-range BT.709 4:2:0 for broad hardware support.
    cmd += [
        "-filter_complex", graph,
        "-map", "0:v", "-map", "[aout]",
        "-vf", "scale=in_range=full:out_range=limited:in_color_matrix=bt601:"
               "out_color_matrix=bt709,format=yuv420p",
        "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-r", str(FPS),
        "-pix_fmt", "yuv420p", "-profile:v", "high", "-level", "4.1",
        "-color_range", "tv", "-colorspace", "bt709",
        "-color_primaries", "bt709", "-color_trc", "bt709",
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000",
        "-movflags", "+faststart", "-frames:v", str(TOTAL_F), "-t", "%.3f" % TOTAL,
        FINAL,
    ]
    run(cmd, quiet=False)
    print("final:", FINAL, "duration %.3f s" % TOTAL)


if __name__ == "__main__":
    stage = sys.argv[1] if len(sys.argv) > 1 else "all"
    if stage in ("stage1", "all"):
        stage1()
    if stage in ("stage2", "all"):
        stage2()
