#!/usr/bin/env python3
"""Generates Blunder Dungeon's music, ambience and sound effects with ElevenLabs.

Run from the repo root:

    python3 tools/gen_eleven.py --dry-run        # what it would make; spends nothing
    python3 tools/gen_eleven.py                  # make whatever is missing
    python3 tools/gen_eleven.py --redo boss wrong  # remake named items

Needs ffmpeg, numpy, elevenlabs and python-dotenv. The key comes from
ELEVENLABS_API_KEY in .env.local (git-ignored; never put it in code).

Every generation costs credits, so what the API sends back is kept in
eleven_src/ (outside git) and a run only asks for what is missing there.
Trimming, looping and levelling run on those raw files, so changing them here
and running again costs nothing. What the game loads:

- mygame/sounds/eleven/music/<slot>.ogg  a loop per place in the game (Music
  in app/fx/music.rb), plus the win and lose jingles, which play once.
- mygame/sounds/eleven/ambience.ogg      the dungeon's air, a seamless loop.
- mygame/sounds/eleven/sfx/<name>.wav    stands in for mygame/sounds/<name>.wav,
  levelled to the loudness of the synthesized sound it replaces, so the
  game's gains still hold.
- mygame/app/generated/eleven.rb         lists what exists, for Sfx and Music.

Adapted from Pachinight's tools/gen_eleven.py.
"""
import argparse
import math
import os
import re
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
RAW = os.path.join(ROOT, "eleven_src")
SOUNDS = os.path.join(ROOT, "mygame", "sounds")
OUT = os.path.join(SOUNDS, "eleven")
INDEX = os.path.join(ROOT, "mygame", "app", "generated", "eleven.rb")
RATE = 44100

# --- Music -------------------------------------------------------------------

MUSIC_MODEL = "music_v2_5"
LOOP_SECONDS = 60          # each loop's generation; the loop is this less the crossfade
CROSSFADE = 3.0
MUSIC_LUFS = -18.0         # background: under the effects
JINGLE_LUFS = -15.0
QUALITY = 4                # Vorbis -q:a, about 128 kbps

STYLE = ("Dark fantasy chiptune for a pixel-art chess roguelike set in a torch-lit dungeon of "
         "ghosts made from the player's own mistakes. ")
LOOP = ("Instrumental. A seamless background loop for a video game: steady from start to finish, "
        "no intro, no build-down, no fade-out, no ending.")

# slot => [prompt, seconds, loops?]
MUSIC = {
    "title": ["Title theme: slow and ominous but inviting, a lonely music-box melody in a minor key over a deep "
              "organ drone, low cellos and a distant choir. 70 BPM.", LOOP_SECONDS, True],
    "explore": ["Map exploration: mysterious and steady, plucked harp and soft chiptune arpeggios over low strings "
                "and a slow frame drum, minor key, curious rather than scary. 90 BPM.", LOOP_SECONDS, True],
    "puzzle": ["Music for thinking through a chess puzzle in a haunted crypt: minimal and hypnotic, soft dark "
               "ambient pads, a quiet ticking pulse, sparse celesta notes. Very calm and unobtrusive, it leaves "
               "room to concentrate. 70 BPM.", LOOP_SECONDS, True],
    "boss": ["Boss battle: driving and menacing, pounding war drums, aggressive low brass and a gritty chiptune "
             "bass, urgent minor-key strings and a dark choir chant. 140 BPM.", LOOP_SECONDS, True],
    "shop": ["Shop of a sly pawnbroker deep in the dungeon: playful and a little shady, pizzicato strings, "
             "accordion and a plucky harpsichord in a swinging minor-key waltz, candlelit and cozy. 110 BPM.",
             LOOP_SECONDS, True],
    "victory": ["Short triumphant victory fanfare: bright brass, timpani and chiptune sparkle, a heroic "
                "major-key resolution that ends on a held chord. Instrumental.", 12, False],
    "defeat": ["Short somber game-over theme: a slow descending cello line and a tolling bell in a minor key, "
               "ending quietly. Instrumental.", 12, False],
}

# --- Ambience ------------------------------------------------------------------

AMBIENCE = ("Underground stone dungeon ambience: distant water drips echoing in a cavern, a faint low wind "
            "through tunnels, the soft crackle of a wall torch. No music, no voices.", 20)
AMBIENCE_LUFS = -30.0

# --- Sound effects -----------------------------------------------------------

SFX_MODEL = "eleven_text_to_sound_v3"
DRY = " Single short dry sound, no reverb tail."

# name => [prompt, seconds to ask for (0.5 at least), longest to keep]
SFX = {
    "pick": ["A wooden chess piece lifted off a wooden board: a tiny soft wooden tick." + DRY, 0.5, 0.2],
    "place": ["A wooden chess piece set down firmly on a wooden chess board: one clean solid knock." + DRY, 0.5, 0.3],
    "capture": ["A heavy wooden chess piece slammed down to capture, the taken piece knocked over and rattling "
                "on the board." + DRY, 0.7, 0.55],
    "correct": ["Magical success chime in a fantasy game: two bright bell notes rising, with a sparkle.", 0.8, 0.8],
    "wrong": ["Fantasy game damage: a dull heavy thump with a low ghostly growl as the player is hurt." + DRY,
              0.7, 0.6],
    "potion": ["A small glass potion bottle uncorked and gulped, magic liquid bubbling.", 0.9, 0.9],
    "shield": ["A magic shield of wind blocking a hit: an airy, quick whoosh.", 0.6, 0.6],
    "phoenix": ["A phoenix rising from flames: a fiery whoosh with a bright bird cry, magical.", 1.6, 1.6],
    "banish": ["A ghost banished in a fantasy game: an eerie ghostly wail fading away into a magical sparkle.",
               1.6, 1.6],
    "boss_hit": ["A massive blow landing on a giant undead monster: a crunching hit with a booming low end and "
                 "stone cracking." + DRY, 1.0, 1.0],
    "boss_die": ["A huge undead lich boss destroyed: its roar fading, stone crumbling and a magical explosion.",
                 2.6, 2.6],
    "hint": ["A soft magical shimmer: a few twinkling chimes as a mystic glow appears. Gentle.", 0.9, 0.9],
    "coin": ["A few gold coins clinking into a leather pouch." + DRY, 0.5, 0.5],
    "buy": ["A purchase at a medieval shop: coins dropped on a wooden counter and a small bell ding.", 0.9, 0.9],
    "relic": ["Picking up a legendary magical relic: a glowing ascending chime over a warm magical hum.", 1.3, 1.3],
    "heal": ["A healing spell in a fantasy game: soft warm rising chimes and a gentle magical glow.", 1.1, 1.1],
    "step": ["Footsteps on stone in a dungeon, then a heavy old wooden door creaking open.", 1.6, 1.6],
    "death": ["Player death in a dark fantasy game: a low tolling bell, a fading heartbeat and a cold ghostly "
              "exhale.", 2.2, 2.2],
    "descend": ["Going down deep stone stairs into a dungeon: a deep rumble and rushing wind, then a heavy door "
                "slamming shut.", 1.6, 1.6],
    "deny": ["A dull short wooden clunk: an action that is not allowed in a game." + DRY, 0.5, 0.3],
}
SFX_GATE = 0.02
SFX_FADE = 0.02


# --- Audio helpers -------------------------------------------------------------

def decode(path, channels):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", str(channels),
                          "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
    y = np.frombuffer(raw, "<f4").astype(float)
    return y if channels == 1 else y.reshape(-1, channels)


def write_wav(path, y):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    ch = 1 if y.ndim == 1 else y.shape[1]
    pcm = (np.clip(y, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def write_ogg(path, y):
    tmp = os.path.join(os.path.dirname(path), "." + os.path.basename(path) + ".wav")
    write_wav(tmp, y)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(QUALITY), path],
                   check=True)
    os.remove(tmp)


def rms(y):
    return math.sqrt(max((y ** 2).mean(), 1e-12))


def trim(y, gate, pad=0.01):
    loud = np.abs(y if y.ndim == 1 else y.mean(axis=1))
    on = np.nonzero(loud > loud.max() * gate)[0]
    if len(on) == 0:
        return y
    p = int(pad * RATE)
    return y[max(on[0] - p, 0):min(on[-1] + p, len(y))]


def fade_out(y, seconds):
    n = min(int(seconds * RATE), len(y))
    if n:
        y = y.copy()
        ramp = np.linspace(1, 0, n)
        y[-n:] *= ramp if y.ndim == 1 else ramp[:, None]
    return y


def body(y, drop=10.0, block=0.25):
    """Cuts a quiet intro or fade-out so a loop never dips at its seam."""
    w = int(block * RATE)
    mono = y.mean(axis=1) if y.ndim == 2 else y
    levels = np.array([20 * math.log10(rms(mono[i:i + w])) for i in range(0, len(mono) - w + 1, w)])
    loud = np.nonzero(levels >= np.median(levels) - drop)[0]
    return y[loud[0] * w:(loud[-1] + 1) * w]


def loop(y, seconds):
    """Folds the last `seconds` over the first with an equal-power crossfade."""
    n = int(seconds * RATE)
    head, mid, tail = y[:n], y[n:len(y) - n], y[len(y) - n:]
    t = np.linspace(0, math.pi / 2, n)
    t = t[:, None] if y.ndim == 2 else t
    return np.concatenate([mid, tail * np.cos(t) + head * np.sin(t)])


def lufs(path):
    log = subprocess.run(["ffmpeg", "-nostats", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    summary = log[log.rindex("Summary:"):]
    return float(re.search(r"I:\s+(-?[\d.]+) LUFS", summary).group(1))


def level_to(y, target):
    """Scales y to `target` LUFS (measured through a temporary file), peaks under -1 dBFS."""
    tmp = os.path.join(RAW, ".measure.wav")
    write_wav(tmp, y)
    gain = 10 ** ((target - lufs(tmp)) / 20)
    os.remove(tmp)
    y = y * gain
    peak = np.abs(y).max()
    return y * (0.89 / peak) if peak > 0.89 else y


# --- Generation (the only part that spends credits) ----------------------------

def client():
    from dotenv import load_dotenv
    from elevenlabs import ElevenLabs

    load_dotenv(os.path.join(ROOT, ".env.local"))
    key = os.environ.get("ELEVENLABS_API_KEY")
    if not key:
        raise SystemExit("ELEVENLABS_API_KEY is not set in .env.local")
    return ElevenLabs(api_key=key)


def save(path, chunks):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    part = path + ".part"
    with open(part, "wb") as f:
        for chunk in chunks:
            f.write(chunk)
    os.replace(part, path)


def jobs():
    out = []
    for slot, (prompt, seconds, loops) in MUSIC.items():
        text = STYLE + prompt + (" " + LOOP if loops else "")
        out.append(("music", slot, os.path.join(RAW, "music", f"{slot}.mp3"), (text, seconds)))
    out.append(("ambience", "ambience", os.path.join(RAW, "ambience.mp3"), AMBIENCE))
    for name, (prompt, seconds, _) in SFX.items():
        out.append(("sfx", name, os.path.join(RAW, "sfx", f"{name}.mp3"), (prompt, seconds)))
    return out


def generate(api, kind, request, path):
    if kind == "music":
        text, seconds = request
        audio = api.music.compose(prompt=text, music_length_ms=int(seconds * 1000), model_id=MUSIC_MODEL,
                                  force_instrumental=True)
    elif kind == "ambience":
        text, seconds = request
        audio = api.text_to_sound_effects.convert(text=text, model_id=SFX_MODEL, duration_seconds=seconds,
                                                  loop=True, prompt_influence=0.5, output_format="mp3_44100_128")
    else:
        text, seconds = request
        audio = api.text_to_sound_effects.convert(text=text, model_id=SFX_MODEL, duration_seconds=seconds,
                                                  prompt_influence=0.6, output_format="mp3_44100_128")
    save(path, audio)


# --- Processing (free: runs on the raw files) ----------------------------------

def build_music():
    made = []
    for slot, (_, _, loops) in MUSIC.items():
        src = os.path.join(RAW, "music", f"{slot}.mp3")
        if not os.path.exists(src):
            continue
        y = decode(src, 2)
        if loops:
            y = loop(body(y), CROSSFADE)
            y = level_to(y, MUSIC_LUFS)
        else:
            y = fade_out(trim(y, 0.01), 1.5)
            y = level_to(y, JINGLE_LUFS)
        write_ogg(os.path.join(OUT, "music", f"{slot}.ogg"), y)
        made.append((slot, loops, len(y) / RATE))
    return made


def build_ambience():
    src = os.path.join(RAW, "ambience.mp3")
    if not os.path.exists(src):
        return False
    y = decode(src, 2)
    y = loop(y, 0.5)
    write_ogg(os.path.join(OUT, "ambience.ogg"), level_to(y, AMBIENCE_LUFS))
    return True


def build_sfx():
    made = []
    for name, (_, _, keep) in SFX.items():
        src = os.path.join(RAW, "sfx", f"{name}.mp3")
        if not os.path.exists(src):
            continue
        y = trim(decode(src, 1), SFX_GATE)
        y = y - y.mean()
        n = int(keep * RATE)
        if len(y) > n:
            y = fade_out(y[:n], SFX_FADE)
        synth = os.path.join(SOUNDS, f"{name}.wav")
        target = rms(decode(synth, 1)) if os.path.exists(synth) else 0.1
        y = y * (target / rms(y))
        peak = np.abs(y).max()
        if peak > 0.95:
            y = y * (0.95 / peak)
        write_wav(os.path.join(OUT, "sfx", f"{name}.wav"), fade_out(y, 0.005))
        made.append(name)
    return made


def write_index(music, ambience, sfx):
    os.makedirs(os.path.dirname(INDEX), exist_ok=True)
    lines = ["# Written by tools/gen_eleven.py: the ElevenLabs audio that exists.", ""]
    lines.append("ELEVEN_SFX = %w[" + " ".join(sorted(sfx)) + "]")
    lines.append("ELEVEN_MUSIC = {")
    for slot, loops, secs in music:
        lines.append(f"  '{slot}' => {{ loops: {'true' if loops else 'false'}, seconds: {secs:.1f} }},")
    lines.append("}")
    lines.append(f"ELEVEN_AMBIENCE = {'true' if ambience else 'false'}")
    with open(INDEX, "w") as f:
        f.write("\n".join(lines) + "\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--redo", nargs="*", default=[])
    args = ap.parse_args()
    todo = [j for j in jobs() if j[1] in args.redo or not os.path.exists(j[2])]
    secs = sum(j[3][1] for j in todo)
    print(f"{len(todo)} to generate ({secs:.0f} s of audio): " + ", ".join(j[1] for j in todo))
    if args.dry_run:
        return
    if todo:
        api = client()
        for kind, name, path, request in todo:
            print(f"  {kind} {name} ...", flush=True)
            try:
                generate(api, kind, request, path)
            except Exception as e:  # keep going; a rerun asks again for what failed
                print(f"    failed: {e}", file=sys.stderr)
    music = build_music()
    ambience = build_ambience()
    sfx = build_sfx()
    write_index(music, ambience, sfx)
    print(f"built {len(music)} music, ambience={ambience}, {len(sfx)} sfx")


if __name__ == "__main__":
    main()
