"""Cuts the sound showcase, build/video/iced-in-sounds.mp4, from a film with a sound log.

Film first (Movie Maker, music muted, every effect logged with its frame):

    godot --path . --write-movie build/film-sounds/frame.png --fixed-fps 60 res://scenes/dev/film.tscn \
      -- --persona=film --quiet --autoplay=average --seed=7 --sfx-only --sound-log=<abs>/build/film-sounds/sounds.tsv

then, from the project folder: python scripts/dev/make_sound_video.py

Each effect gets a clip of the moment it plays in that run (the most isolated one), with a caption
whose name lights up while it sounds and the effect's waveform with a playhead. An effect the run
never played is shown on its own over a still. Then each music loop plays from its start over
footage of the run. At the default volumes the game plays music well under the effects, so the
loops are raised together to MUSIC_VS_EFFECTS LU under the effects' loudness, keeping their levels
against each other; the script prints how far that is from the in-game balance.
Needs ffmpeg on PATH. The film's frames stay in build/film-sounds (delete them when done).
"""

import json
import math
import re
import shutil
import subprocess
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FILM = ROOT / "build" / "film-sounds"
WORK = ROOT / "build" / "sound-video"
OUT = ROOT / "build" / "video" / "iced-in-sounds.mp4"
FPS = 60
# film.gd counts a frame in _process; the movie's frame index is this much higher (checked by
# matching logged frames to onsets in frame.wav, see align()).
FRAME_OFFSET = None

FONT_BOLD = "art/fonts/ChakraPetch-Bold.ttf"
FONT_SEMI = "art/fonts/ChakraPetch-SemiBold.ttf"
FONT_MED = "art/fonts/ChakraPetch-Medium.ttf"
TEXT = "0xf3f8f9"
DIM = "0x93c1cb"
ACCENT = "0xffa424"
VEIL = "0x072b35"

# (group, [(sound, name, what you hear, when)])
EFFECTS = [
    ("Interface", [
        ("ui_move", "Menu move", "mitten pat", "focus moves to a button or card"),
        ("ui_select", "Menu select", "bright peep", "a button is pressed"),
        ("ui_back", "Menu back", "low peep", "back, close or pause"),
        ("pick", "Upgrade pick", "kalimba pluck", "an upgrade card is chosen"),
    ]),
    ("Walls", [
        ("wall_start", "Wall start", "shovel biting snow", "a wall starts to grow"),
        ("turn", "Turn", "shovel swish", "the wall direction turns"),
        ("blocked", "Blocked", "penguin \"nope\" honk", "a click or power-up is refused"),
        ("snap", "Snap", "packed-snow thump, ice ring", "one half of a wall finishes"),
    ]),
    ("Pens and balls", [
        ("capture", "Capture", "pouring snow, kalimba sparkle", "space is filled (bigger = lower)"),
        ("lock", "Pen lock", "kalimba fifth and a coo", "a pen locks (each a step higher)"),
        ("break", "Break", "cracking ice and a squawk", "a ball breaks a growing wall"),
        ("shield", "Packed snow", "boing", "the Packed Snow upgrade saves a wall"),
        ("split", "Split", "pop and two chick peeps", "a ball splits in two"),
    ]),
    ("Power-ups", [
        ("freeze", "Fish Bucket", "tin bucket, splash and frost", "the freeze power-up is used"),
        ("repel", "Foghorn", "two-note foghorn", "the repel power-up is used"),
    ]),
    ("Progress", [
        ("level_up", "Level up", "kalimba run and cheers", "score fills the level bar"),
        ("clear", "Stage clear", "colony cheers", "every pen is locked"),
        ("game_over", "Game over", "music box winding down", "the last mitten is lost"),
        ("victory", "Victory", "brassy fanfare", "the final stage is cleared"),
    ]),
]

# (loop, name, description)
MUSIC = [
    ("menu", "Menu", "pads and bells"),
    ("waddle_parade", "Waddle Parade", "bouncy marimba and tuba"),
    ("aurora", "Aurora", "ambient pads and glass"),
    ("fishing_hole", "Fishing Hole", "lo-fi jazz shuffle"),
    ("snowfall_waltz", "Snowfall Waltz", "music box in 3/4"),
    ("last_mitten", "Last Mitten", "tense D-minor chase"),
]
# Playback levels come from scripts/audio.gd (LEVELS, MUSIC_LEVELS). The film's effects went
# through the SFX bus (default 0.8) and Master (default 0.8); music plays through the Music bus
# (default 0.6) and Master, so that is what is added to the dry files here.
SFX_CHAIN_DB = 20 * math.log10(0.8 * 0.8)
MUSIC_CHAIN_DB = 20 * math.log10(0.6 * 0.8)
MUSIC_VS_EFFECTS = -3.0


def loudness(inputs, graph="[0:a]anull"):
    """Integrated loudness (LUFS) of what the filter graph makes of ffmpeg inputs."""
    r = run(["ffmpeg", "-hide_banner", *inputs, "-filter_complex", graph + ",ebur128[out]", "-map", "[out]",
             "-f", "null", "-"])
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", r.stderr)[-1])


MUSIC_SECONDS = 8.0

LEAD = 0.9  # seconds of clip before the effect sounds
SEGMENTS = []


def run(args):
    r = subprocess.run(args, cwd=ROOT, capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit("ffmpeg failed:\n" + " ".join(map(str, args)) + "\n" + r.stderr[-3000:])
    return r


def duration(path):
    with wave.open(str(path)) as w:
        return w.getnframes() / w.getframerate()


def read_log():
    events = []
    for line in (FILM / "sounds.tsv").read_text().splitlines():
        frame, name = line.split("\t")
        events.append((int(frame), name))
    return events


def film_frames():
    return len(list(FILM.glob("frame*.png")))


def wav_envelope(path, hop):
    """RMS per hop seconds of any wav (decoded by ffmpeg to 16-bit mono), as 0..1."""
    import array
    rate = 12000
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(rate),
                          "-f", "s16le", "-"], capture_output=True, check=True).stdout
    a = array.array("h", raw)
    step = max(1, int(rate * hop))
    return [math.sqrt(sum(x * x for x in a[i:i + step]) / step) / 32768.0 for i in range(0, len(a), step)]


def align(events):
    """The frame offset from film.gd's logged frame to where the effect is heard in frame.wav:
    the median, over effects with nothing else logged near them, of the first quarter-frame whose
    level is 4x the level just before."""
    q = 4
    env = wav_envelope(FILM / "frame.wav", 1 / (FPS * q))
    frames = [f for f, _ in events]
    found = []
    for f, _ in events:
        if any(0 < abs(g - f) < 24 for g in frames):
            continue
        c = f * q
        if c - 80 < 0 or c + 60 >= len(env):
            continue
        floor = sum(env[c - 80:c - 40]) / 40
        for i in range(c - 40, c + 60):
            if env[i] > floor * 4 + 0.002:
                found.append((i - c) / q)
                break
    if not found:
        return 0
    found.sort()
    return round(found[len(found) // 2])


def textfile(name, text):
    p = WORK / "txt" / name
    p.write_text(text, encoding="utf-8")
    return p.relative_to(ROOT).as_posix()


def dt(font, size, color, x, y, text_path, enable=None, alpha=None):
    s = f"drawtext=fontfile={font}:textfile={text_path}:expansion=none:fontsize={size}:fontcolor={color}:x={x}:y={y}"
    if alpha:
        s += f":alpha='{alpha}'"
    if enable:
        s += f":enable='{enable}'"
    return s


PANEL = (690, 566, 570, 134)  # x, y, w, h of the caption panel (bottom right, over the sea)
WAVE_AT = (PANEL[0] + PANEL[2] - 172, PANEL[1] + 16)  # the waveform, 150 x 44


def caption(key, kicker, name, lines, hit=None):
    """Filters drawing the caption panel. lines: [(label, text)] under the name. hit: (t0, t1) when
    the name lights up."""
    x, y, w, h = PANEL
    k = textfile(f"{key}_k.txt", kicker.upper())
    n = textfile(f"{key}_n.txt", name)
    f = [
        f"drawbox=x={x}:y={y}:w={w}:h={h}:color={VEIL}@0.86:t=fill",
        f"drawbox=x={x}:y={y}:w=5:h={h}:color={DIM}@0.9:t=fill",
        dt(FONT_SEMI, 14, DIM, x + 22, y + 13, k),
        dt(FONT_BOLD, 34, TEXT, x + 22, y + 32, n),
    ]
    for i, (label, text) in enumerate(lines):
        ly = y + 82 + i * 24
        f.append(dt(FONT_SEMI, 16, DIM, x + 22, ly, textfile(f"{key}_l{i}.txt", label)))
        f.append(dt(FONT_MED, 17, TEXT, x + 132, ly - 1, textfile(f"{key}_t{i}.txt", text)))
    if hit:
        on = f"between(t,{hit[0]:.3f},{hit[1]:.3f})"
        f += [
            f"drawbox=x={x}:y={y}:w=5:h={h}:color={ACCENT}:t=fill:enable='{on}'",
            dt(FONT_BOLD, 34, ACCENT, x + 22, y + 32, n, enable=on),
        ]
    return f


def waveform(sound):
    p = WORK / f"wave_{sound}.png"
    if not p.exists():
        run(["ffmpeg", "-v", "error", "-y", "-i", f"audio/{sound}.wav", "-filter_complex",
             "aformat=channel_layouts=mono,showwavespic=s=150x44:colors=0xe6f8ff:scale=lin:draw=full",
             "-frames:v", "1", p.relative_to(ROOT).as_posix()])
    return p.relative_to(ROOT).as_posix()


def encode_segment(index, inputs, filter_lines, audio_filter, seconds):
    out = WORK / f"seg{index:02d}.mkv"
    script = WORK / f"seg{index:02d}.filter"
    script.write_text(";\n".join(filter_lines + [audio_filter]), encoding="utf-8")
    run(["ffmpeg", "-v", "error", "-y", *inputs, "-/filter_complex", script.relative_to(ROOT).as_posix(),
         "-map", "[v]", "-map", "[a]", "-t", f"{seconds:.4f}", "-r", str(FPS),
         "-c:v", "libx264", "-preset", "fast", "-crf", "12", "-pix_fmt", "yuv420p",
         "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", out.relative_to(ROOT).as_posix()])
    SEGMENTS.append(out)


def frames_input(start_frame, seconds):
    return ["-framerate", str(FPS), "-start_number", str(start_frame), "-i",
            (FILM / "frame%08d.png").relative_to(ROOT).as_posix()]


def card(index, still_frame, title, subtitle, seconds, fade_in=0.0, fade_out=0.0, audio=None):
    """A blurred still of the run with a title; audio: (path, gain_db) or silence."""
    t = textfile(f"card{index}_t.txt", title)
    s = textfile(f"card{index}_s.txt", subtitle)
    v = [f"[0:v]gblur=sigma=18,eq=brightness=-0.12:saturation=0.8,"
         f"drawbox=x=0:y=280:w=1280:h=160:color={VEIL}@0.7:t=fill,"
         f"{dt(FONT_BOLD, 64, TEXT, '(w-text_w)/2', 296, t)},"
         f"{dt(FONT_MED, 24, DIM, '(w-text_w)/2', 384, s)}"]
    if fade_in:
        v[0] += f",fade=t=in:st=0:d={fade_in}"
    if fade_out:
        v[0] += f",fade=t=out:st={seconds - fade_out:.3f}:d={fade_out}"
    v[0] += "[v]"
    inputs = ["-loop", "1", "-framerate", str(FPS), "-i",
              (FILM / f"frame{still_frame:08d}.png").relative_to(ROOT).as_posix()]
    if audio:
        inputs += ["-i", audio[0]]
        a = f"[1:a]aformat=sample_rates=48000:channel_layouts=stereo,volume={audio[1]:.2f}dB,apad,atrim=0:{seconds}[a]"
    else:
        inputs += ["-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo"]
        a = f"[1:a]atrim=0:{seconds}[a]"
    encode_segment(index, inputs, v, a, seconds)


def choose(events, total_frames):
    """For each effect, the logged frame where it sounds most on its own."""
    by_name = {}
    for frame, name in events:
        by_name.setdefault(name, []).append(frame)
    chosen, used = {}, []
    # Rarest first, so an effect that always comes with another (a stage clear with its last pen
    # lock) takes its moment and the common one finds another.
    sounds = sorted((sound for _, items in EFFECTS for sound, *_ in items), key=lambda s: len(by_name.get(s, [])))
    for sound in sounds:
        frames = by_name.get(sound, [])
        dur = duration(ROOT / "audio" / f"{sound}.wav")
        best, best_score = None, None
        for f in frames:
            lo, hi = f - int(0.5 * FPS), f + int((dur + 0.4) * FPS)
            if f - LEAD * FPS < 0 or hi + FPS > total_frames:
                continue
            score = 0.0
            for g, other in events:
                if lo <= g <= hi and not (g == f and other == sound):
                    score += 3.0 if other != sound else 1.0
            for a, b in used:
                if f - LEAD * FPS < b and hi > a:
                    score += 6.0  # same moment as another effect's clip
            if best_score is None or score < best_score:
                best, best_score = f, score
        if best is not None:
            chosen[sound] = best
            used.append((best - LEAD * FPS, best + (dur + 1.0) * FPS))
    return chosen


def main():
    if WORK.exists():
        shutil.rmtree(WORK)
    (WORK / "txt").mkdir(parents=True)
    events = read_log()
    total = film_frames()
    offset = align(events) if FRAME_OFFSET is None else FRAME_OFFSET
    events = [(f + offset, n) for f, n in events]
    chosen = choose(events, total)
    count = sum(len(items) for _, items in EFFECTS)
    print(f"{total} frames, {len(events)} effects logged, frame offset {offset:+d}")
    still = total // 2

    seg = 0
    card(seg, still, "Iced In", "Sound showcase: 19 effects and 6 music loops", 3.2, fade_in=0.6)
    seg += 1
    card(seg, 365 + 60, "Sound effects", "Each in the moment it plays in a real run (music muted)", 2.2)
    seg += 1

    n = 0
    report = []
    for group, items in EFFECTS:
        for sound, name, sounds_like, when in items:
            n += 1
            dur = duration(ROOT / "audio" / f"{sound}.wav")
            kicker = f"Effect {n:02d} / {count}  ·  {group}"
            lines = [("Sounds like", sounds_like), ("Plays when", when)]
            wave_png = waveform(sound)
            hit = (LEAD, LEAD + max(dur, 0.35))
            if sound in chosen:
                f = chosen[sound]
                seconds = LEAD + min(max(dur + 0.9, 1.9), 4.2)
                start = f - round(LEAD * FPS)
                inputs = frames_input(start, seconds) + ["-ss", f"{start / FPS:.4f}", "-t", f"{seconds:.4f}",
                                                         "-i", (FILM / "frame.wav").relative_to(ROOT).as_posix()]
                v_in = "[0:v]"
                a = (f"[1:a]aformat=sample_rates=48000:channel_layouts=stereo,"
                     f"afade=t=in:st=0:d=0.02,afade=t=out:st={seconds - 0.12:.3f}:d=0.12[a]")
                report.append(f"{sound:11s} film {f / FPS:7.2f} s")
            else:
                seconds = LEAD + max(dur + 0.9, 1.9)
                lines[1] = ("Plays when", when + " (not in this run)")
                inputs = ["-loop", "1", "-framerate", str(FPS), "-i",
                          (FILM / f"frame{still:08d}.png").relative_to(ROOT).as_posix(),
                          "-i", f"audio/{sound}.wav"]
                v_in = "[0:v]gblur=sigma=14,eq=brightness=-0.08,"
                level = LEVELS[sound] + SFX_CHAIN_DB
                a = (f"[1:a]aformat=sample_rates=48000:channel_layouts=stereo,volume={level:.2f}dB,"
                     f"adelay={int(LEAD * 1000)}:all=1,apad,atrim=0:{seconds:.4f}[a]")
                report.append(f"{sound:11s} not in the film: played on its own")
            px, py = WAVE_AT
            v = [f"{v_in}{','.join(caption(f's{seg}', kicker, name, lines, hit))}[base]",
                 f"movie={wave_png}[wave]",
                 f"[base][wave]overlay=x={px}:y={py}[withwave]",
                 f"color=c=0xffa424:s=2x44:r={FPS}[head]",
                 f"[withwave][head]overlay=x='{px}+150*(t-{LEAD})/{dur:.4f}':y={py}:"
                 f"enable='between(t,{LEAD},{LEAD + dur:.4f})':eval=frame:shortest=0,"
                 f"trim=duration={seconds:.4f}[v]"]
            encode_segment(seg, inputs, v, a, seconds)
            seg += 1

    card(seg, total - 120, "Music", "Each loop from its start", 2.2)
    seg += 1
    # The effects' loudness, and the music's at the in-game balance, both over what's shown.
    fx_list = WORK / "fx.txt"
    fx_list.write_text("".join(f"file '{p.name}'\n" for p in SEGMENTS[2:-1]))
    fx_i = loudness(["-f", "concat", "-safe", "0", "-i", fx_list.relative_to(ROOT).as_posix()])
    music_i = loudness([a for loop, *_ in MUSIC for a in ("-t", str(MUSIC_SECONDS), "-i", f"audio/music_{loop}.wav")],
                       "".join(f"[{i}:a]aformat=sample_rates=48000:channel_layouts=stereo,"
                               f"volume={MUSIC_LEVELS[loop] + MUSIC_CHAIN_DB:.2f}dB[m{i}];"
                               for i, (loop, *_) in enumerate(MUSIC))
                       + "".join(f"[m{i}]" for i in range(len(MUSIC))) + f"concat=n={len(MUSIC)}:v=0:a=1")
    raise_db = fx_i + MUSIC_VS_EFFECTS - music_i
    report.append(f"effects {fx_i:.1f} LUFS; music in game {music_i:.1f} LUFS ({music_i - fx_i:+.1f} LU), "
                  f"raised {raise_db:+.1f} dB here")
    spans = [total - int(MUSIC_SECONDS * FPS) - 2] + [
        int(total * k / 6) for k in range(1, 6)]
    for i, (loop, name, desc) in enumerate(MUSIC):
        seconds = MUSIC_SECONDS
        gain = MUSIC_LEVELS[loop] + MUSIC_CHAIN_DB + raise_db
        kicker = f"Music {i + 1} / {len(MUSIC)}"
        loop_len = duration(ROOT / "audio" / f"music_{loop}.wav")
        lines = [("Sounds like", desc),
                 ("Plays", ("in menus and on the end screen" if loop == "menu" else "in stages, in rotation")
                  + f"; {loop_len:.0f} s loop")]
        inputs = frames_input(spans[i], seconds) + ["-i", f"audio/music_{loop}.wav"]
        v = [f"[0:v]{','.join(caption(f'm{i}', kicker, name, lines))},trim=duration={seconds}[v]"]
        a = (f"[1:a]aformat=sample_rates=48000:channel_layouts=stereo,atrim=0:{seconds},volume={gain:.2f}dB,"
             f"afade=t=in:st=0:d=0.05,afade=t=out:st={seconds - 1.4:.2f}:d=1.4[a]")
        encode_segment(seg, inputs, v, a, seconds)
        seg += 1

    card(seg, still, "Iced In", "Every sound synthesised in code for the jam", 3.5, fade_out=1.0)

    listing = WORK / "segments.txt"
    listing.write_text("".join(f"file '{p.name}'\n" for p in SEGMENTS))
    joined = WORK / "joined.mkv"
    run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", listing.relative_to(ROOT).as_posix(),
         "-c", "copy", joined.relative_to(ROOT).as_posix()])
    # Two-pass loudness, linear, so the effects keep their dynamics.
    r = run(["ffmpeg", "-hide_banner", "-i", joined.relative_to(ROOT).as_posix(), "-af",
             "loudnorm=I=-14:TP=-1.5:LRA=11:print_format=json", "-f", "null", "-"])
    m = json.loads(re.search(r"\{[^{}]*\"input_i\"[^{}]*\}", r.stderr, re.S).group(0))
    ln = (f"loudnorm=I=-14:TP=-1.5:LRA=11:linear=true:measured_I={m['input_i']}:measured_TP={m['input_tp']}:"
          f"measured_LRA={m['input_lra']}:measured_thresh={m['input_thresh']}:offset={m['target_offset']}")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    run(["ffmpeg", "-v", "error", "-y", "-i", joined.relative_to(ROOT).as_posix(),
         "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p",
         "-vf", "scale=out_color_matrix=bt709", "-colorspace", "bt709", "-color_primaries", "bt709",
         "-color_trc", "bt709", "-af", ln, "-ar", "48000", "-c:a", "aac", "-b:a", "192k",
         "-movflags", "+faststart", OUT.relative_to(ROOT).as_posix()])
    print("\n".join(report))
    print(f"loudness {m['input_i']} LUFS before normalising to -14")
    print(f"written {OUT}")


def gd_levels(const):
    """A {name: dB} const dictionary from scripts/audio.gd."""
    src = (ROOT / "scripts" / "audio.gd").read_text(encoding="utf-8")
    body = re.search(r"const " + const + r" := \{(.*?)\}", src, re.S).group(1)
    return {k: float(v) for k, v in re.findall(r'"(\w+)":\s*(-?[\d.]+)', body)}


LEVELS = gd_levels("LEVELS")
MUSIC_LEVELS = gd_levels("MUSIC_LEVELS")

if __name__ == "__main__":
    main()
