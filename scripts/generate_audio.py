#!/usr/bin/env python3
"""
Generate the guided-meditation audio matrix for LahLah Zen.

Sessions:
  original     -> from Resources/transcript.txt (timestamped). FLEXIBLE length:
                  produces an `intro` clip (lines 1-10) and an `outro` clip
                  (lines 11-12). The app schedules a variable silence between
                  them so the wake-up always lands at the chosen session length.
  awareness10  -> en-Trinh Mai_10 Minute Awareness of Breath.txt (plain, ~10 min)
  awareness5   -> en-Heidi_5 Minute Awareness of Breath.txt (plain, ~5 min)
  sitting10    -> "Just Sitting" (embedded below, ~10 min). TIMELINE-placed: each
                  section starts at its scripted timestamp; closes with the bell.
  meditation   -> no narration: an opening and a closing bell (`meditation-intro`
                  / `-outro`), shared by the 10/20/30/60-minute Meditation practices.

Every guided recording is delivered as an `intro` + `outro` pair, split in the quiet
gap before its closing (see split_clip). The app puts a variable silence between them,
so the clock works for every practice and the ending lands exactly on the chosen length.

Bell: a struck meditation bell synthesised from inharmonic partials (see
bell_wav). It is mixed in AFTER the voice is mastered, so the voice's slow-down,
reverb and loudness normalisation never smear it.

Voices:
  en-f  English female  (neural)  -> original: re-paced from the EXISTING anna m4a
                                      others : pocket-tts cloned from that same anna voice
  en-m  English male    (neural)  -> pocket-tts cloned from a `say` Daniel reference
  zh-f  中文 female      (Apple)   -> say Tingting (Mandarin)
  zh-m  中文 male        (Apple)   -> say "Eddy (Chinese (China mainland))"

Output: MindfulnessPractice/Resources/audio/<session>-<voice>-intro|-outro.m4a
Resumable: existing outputs are skipped (pass --force to rebuild the named
session). TTS chunks are cached by text hash in build/audiowork, so a rebuild
only re-synthesises lines that changed.

Usage: generate_audio.py [all|original|awareness10|awareness5|sitting10|meditation|bell] [--force]
"""
import os, re, subprocess, sys, hashlib, wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "MindfulnessPractice", "Resources")
OUT = os.path.join(RES, "audio")
WORK = os.path.join(ROOT, "build", "audiowork")
os.makedirs(OUT, exist_ok=True)
os.makedirs(WORK, exist_ok=True)
SR = 24000

def run(cmd, **kw):
    return subprocess.run(cmd, check=True, capture_output=True, text=True, **kw)

def dur(path):
    r = run(["ffprobe","-v","error","-show_entries","format=duration",
             "-of","default=noprint_wrappers=1:nokey=1", path])
    return float(r.stdout.strip())

# ---------------------------------------------------------------- ffmpeg helpers
def silence(seconds, path):
    run(["ffmpeg","-y","-f","lavfi","-i",f"anullsrc=r={SR}:cl=mono",
         "-t",f"{seconds:.3f}", path])

def to_wav(src, path):
    run(["ffmpeg","-y","-i",src,"-ar",str(SR),"-ac","1", path])

def concat_wavs(parts, path):
    lst = path + ".txt"
    with open(lst,"w") as f:
        for p in parts:
            f.write(f"file '{p}'\n")
    run(["ffmpeg","-y","-f","concat","-safe","0","-i",lst,"-ar",str(SR),"-ac","1", path])

def wav_dur(path):
    """Duration of a PCM wav. pocket-tts writes *streaming* wavs whose header
    claims 1e9 frames, so never trust nframes alone: cap it by the bytes that
    are actually in the file."""
    with wave.open(path) as w:
        frame_bytes = w.getnchannels() * w.getsampwidth()
        on_disk = max(os.path.getsize(path) - 44, 0) // frame_bytes
        return min(w.getnframes(), on_disk) / float(w.getframerate())

BELL_SR = 44100
BELL_LEN = 16.0          # seconds of bell audio (strike -> inaudible)
BELL = os.path.join(WORK, "bell_struck.wav")

def bell_wav(path=BELL, sr=BELL_SR):
    """A struck meditation bell / singing bowl.

    Real bells are *inharmonic*: their overtones sit at non-integer ratios of
    the fundamental (Himalayan bowl ~1 : 2.76 : 5.40 : 8.93 : 13.3), each high
    partial dies faster than the one below, and every partial is a pair of
    slightly detuned modes whose beating gives the slow "wah" shimmer. Add a
    short mallet strike and a little room, and it reads as a bell rather than
    a synth tone.
    """
    import numpy as np
    from scipy import signal
    f0 = 293.66                                   # D4: warm, clear, not shrill
    #           ratio  amp   T60(s) beat(Hz)
    partials = [(1.000, 1.00, 15.0, 0.80),
                (2.756, 0.60,  9.0, 1.30),
                (5.404, 0.32,  5.0, 2.00),
                (8.933, 0.17,  2.8, 2.70),
                (13.34, 0.08,  1.4, 3.40),
                (18.64, 0.04,  0.7, 4.10)]
    n = int(sr * BELL_LEN)
    t = np.arange(n) / sr
    rng = np.random.default_rng(108)
    y = np.zeros(n)
    for ratio, amp, t60, beat in partials:
        f = f0 * ratio
        env = np.exp(-6.91 * t / t60)             # -60 dB at t60
        p1, p2 = rng.uniform(0, 2 * np.pi, 2)
        y += amp * env * (0.62 * np.sin(2 * np.pi * (f - beat / 2) * t + p1)
                          + 0.38 * np.sin(2 * np.pi * (f + beat / 2) * t + p2))
    y *= 1 - np.exp(-t / 0.002)                   # 2 ms mallet attack
    # the strike itself: a few ms of band-passed noise
    b, a = signal.butter(2, [1500 / (sr / 2), 6000 / (sr / 2)], "band")
    y += 0.10 * signal.lfilter(b, a, rng.standard_normal(n) * np.exp(-t / 0.010))
    # small warm room: convolve with a low-passed, exponentially decaying noise tail
    ir_n = int(sr * 2.4)
    ir_t = np.arange(ir_n) / sr
    ir = rng.standard_normal(ir_n) * np.exp(-6.91 * ir_t / 2.4)
    bl, al = signal.butter(1, 4000 / (sr / 2))
    ir = signal.lfilter(bl, al, ir)
    wet = signal.fftconvolve(y, ir)[:n]
    wet *= 0.30 * np.sqrt(np.mean(y ** 2) / max(np.mean(wet ** 2), 1e-12))
    y = y + wet
    fade = int(sr * 2.0)
    y[-fade:] *= np.linspace(1, 0, fade) ** 2
    y *= 0.50 / np.max(np.abs(y))                 # peak -6 dBFS: clear, never startling
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((y * 32767).astype("<i2").tobytes())
    return path

def calm_master(src, out_path, tempo=0.94, warm=True):
    """Slow slightly, warm + gentle reverb, normalise. Encodes AAC when out_path
    is .m4a, otherwise writes 44.1 kHz PCM (for further mixing)."""
    chain = [f"atempo={tempo}"]
    if warm:
        chain += ["aecho=0.85:0.9:90:0.22","lowpass=f=8200"]
    chain += ["dynaudnorm=p=0.7:m=8","afade=t=in:st=0:d=0.6"]
    af = ",".join(chain)
    codec = ["-c:a","aac","-b:a","96k"] if out_path.endswith(".m4a") else []
    run(["ffmpeg","-y","-i",src,"-af",af, *codec,"-ar","44100","-ac","1", out_path])

def mix_bells(voice_wav, bell_times, out_m4a):
    """Lay the struck bell over the mastered voice at each time (seconds) and
    encode the final AAC m4a. The file runs on until the last bell has faded."""
    if not os.path.exists(BELL):
        bell_wav()
    if not bell_times:
        run(["ffmpeg","-y","-i",voice_wav,"-c:a","aac","-b:a","96k","-ar","44100","-ac","1",out_m4a])
        return
    length = wav_dur(voice_wav)
    for bt in bell_times:
        assert 0 <= bt <= length + 1, f"bell at {bt:.1f}s is outside the {length:.1f}s voice track"
    cmd = ["ffmpeg","-y","-i",voice_wav]
    graph = []
    for i, bt in enumerate(bell_times):
        cmd += ["-i", BELL]
        ms = max(int(bt * 1000), 0)
        graph.append(f"[{i+1}]adelay=delays={ms}:all=1[b{i}]")
    ins = "[0]" + "".join(f"[b{i}]" for i in range(len(bell_times)))
    graph.append(f"{ins}amix=inputs={len(bell_times)+1}:duration=longest:normalize=0")
    cmd += ["-filter_complex", ";".join(graph),
            "-c:a","aac","-b:a","96k","-ar","44100","-ac","1", out_m4a]
    run(cmd)

# ---------------------------------------------------------------- TTS backends
DANIEL_REF = os.path.join(WORK,"ref_male.wav")
MALE_VOICE = os.path.join(WORK,"voice_en_m.safetensors")
FEMALE_VOICE = os.path.join(WORK,"voice_en_f.safetensors")
SRC_M4A = os.path.join(RES,"MindfulnessPractice.m4a")

def ensure_en_voices():
    if not os.path.exists(MALE_VOICE):
        run(["say","-v","Daniel","-o",os.path.join(WORK,"ref_male.aiff"),
             "Breathing in, I notice the air moving gently through my body. "
             "Breathing out, I let go, and allow my shoulders to soften and rest. "
             "There is nowhere to be, and nothing to do, but to be here, calmly, with this breath."])
        to_wav(os.path.join(WORK,"ref_male.aiff"), DANIEL_REF)
        run(["pocket-tts","export-voice",DANIEL_REF,MALE_VOICE,"-q"])
    if not os.path.exists(FEMALE_VOICE):
        # Clone the existing "anna" female timbre from a clean segment of the bundled track.
        ref = os.path.join(WORK,"ref_female.wav")
        run(["ffmpeg","-y","-ss","0","-t","13.5","-i",SRC_M4A,"-ar",str(SR),"-ac","1",ref])
        run(["pocket-tts","export-voice",ref,FEMALE_VOICE,"-q"])

def tts_en(text, voice_path, out_wav):
    tmp = out_wav + ".stream.wav"
    run(["pocket-tts","generate","--voice",voice_path,"--text",text,
         "--output-path",tmp,"-q"])
    to_wav(tmp, out_wav)          # rewrite with a correct header (see wav_dur)
    os.remove(tmp)

SAY_VOICE = {"zh-f":"Tingting", "zh-m":"Eddy (Chinese (China mainland))"}
def tts_zh(text, voice_key, out_wav):
    aiff = out_wav + ".aiff"
    run(["say","-v",SAY_VOICE[voice_key],"-r","150","-o",aiff,text])
    to_wav(aiff, out_wav)
    os.remove(aiff)

def synth(text, voice, idx=None):
    """Synthesize one chunk of `text` for `voice`; return wav path. Cached by
    (voice, text) so re-runs only synthesise lines that changed."""
    key = hashlib.sha1(f"{voice}|{text}".encode()).hexdigest()[:16]
    w = os.path.join(WORK, f"tts_{voice}_{key}.wav")
    if os.path.exists(w) and wav_dur(w) > 0.2:
        return w
    if voice == "en-m": tts_en(text, MALE_VOICE, w)
    elif voice == "en-f": tts_en(text, FEMALE_VOICE, w)
    else: tts_zh(text, voice, w)
    return w

# ---------------------------------------------------------------- scripts
def parse_timestamped():
    lines = []
    with open(os.path.join(RES,"transcript.txt")) as f:
        for ln in f:
            ln = ln.strip()
            if not ln: continue
            lines.append(re.sub(r"^\d{2}:\d{2}\s*","",ln))
    return lines  # 12 lines

ORIG_ZH = [
 "舒适地坐在椅子上，双脚平放在地面，身体保持端正。先觉察身体与周围环境的接触，感受自己坐在椅子上，感受你的双脚。",
 "感受双脚踏在地面上。感受膝盖或手肘的弯曲，感受衣物贴在皮肤上的感觉。",
 "让你的目光柔和地放松下来，花一点时间，留意你所听到的每一个声音。",
 "轻轻地把注意力从周围的声音中收回，放在鼻尖上。开始觉察气息在鼻孔间进出的感觉。",
 "留意吸气与呼气之间，空气温度的变化。吸进来的空气，略微凉爽。",
 "比呼出去的空气更凉一些。温柔地跟随你的呼吸，觉察鼻孔中的气息。",
 "带着温柔的觉察，也留意胸腔与腹部的起伏。放松地呼吸，让呼吸自然而不刻意。",
 "只是单纯地，觉察呼吸。",
 "如果你被思绪带走，只要觉察到这一点，再把注意力带回到呼吸上。即使分心一百次，也没有关系，就一百次温柔地回来。只是不断地回到呼吸，觉察那起与落。",
 "现在，用接下来的几分钟，全然地陪伴你的呼吸。",
 "当你准备好时，把注意力从呼吸上移开，用片刻时间，留意周围的声音。",
 "然后，再次感受身体的觉受。当你准备好时，让目光回到周围的房间。如果愿意，可以伸展一下身体，然后继续你的一天。",
]

def load_plain(fname):
    with open(os.path.join(ROOT,"MindfulnessPractice",fname)) as f:
        txt = f.read()
    txt = txt.replace("******","follow")
    txt = re.sub(r"\s+"," ",txt).strip()
    txt = txt.replace("one breath at a time the bell rings", "one breath at a time. The bell rings,")
    # split into sentences, keep terminators
    parts = re.split(r"(?<=[\.\?\!])\s+", txt)
    return [p.strip() for p in parts if p.strip()]

TRINH_ZH = [
 "这是一段觉察呼吸的禅修。",
 "持续地练习这个禅修，能够培养觉察、专注，与内在的平静。",
 "在练习中，心念游走，或是感到昏沉，都是很常见的。",
 "试着放下对于「应该有什么感觉」的期待。",
 "这个练习，是一份邀请——以接纳与好奇，去陪伴当下所升起的一切。",
 "找到一个既稳定又舒适的坐姿，可以坐在椅子上，也可以坐在地上的坐垫上。",
 "如果坐在椅子上，让双脚平放在地面。",
 "坐着，是什么样的感觉呢？",
 "去感受身体被地面、坐垫或椅子所支撑的部位。",
 "下半身安稳地扎根，脊柱与背部向上挺立，却不僵硬，像一座庄严的山，端坐着，带着尊严。",
 "胸膛与心，是敞开的；双肩，柔和地垂落在身体两侧。",
 "眼睛可以闭上，或是微微下垂，柔和地凝视。",
 "脸部与嘴角，都放松下来。",
 "觉察此刻你的注意力在哪里，承认它，然后温柔而坚定地，把注意力转向呼吸的感觉。",
 "你正在吸气，还是在呼气呢？",
 "看看你是否能够跟随气息，在身体里进进出出，感受身体的扩张与收缩，不需要以任何方式去控制呼吸，只是与它同在。",
 "看看你的心，是否已经飘向了过去或未来的念头。",
 "这是完全正常的。",
 "承认你的心飘到了哪里，然后温柔而坚定地，把注意力带回到呼吸，回到吸气与呼气。",
 "或许带着一份好奇——你在哪里，最清晰地感受到呼吸呢？",
 "是空气进入鼻孔的时候，还是胸腔或腹部的起伏？",
 "找到那个地方，让你的注意力，就安住在这里。",
 "注意力会从呼吸，移到过去或未来的念头，或是身体的某些感受。",
 "再一次，这是完全正常的。",
 "当你注意到这一点，这正是一个从迷失与分心中醒来的机会。",
 "于是，把握这个机会，只是单纯地，回到呼吸。",
 "吸气，感受气息流入；觉察吸气与呼气之间，那短暂的停顿。",
 "呼气，感受气息流出，释放到空间之中，尽你所能，与这次呼气，长久地同在。",
 "每一次吸气，都是一个重新开始的机会；每一次呼气，都是一次放下的机会。",
 "看看此刻你的注意力在哪里；如果它已经离开了呼吸，承认是什么吸引了你，然后温柔而坚定地，把注意力带回呼吸。",
 "就是这样，这就是练习。",
 "以呼吸，支持你安住在当下这一刻。",
 "它是一个锚，你随时都可以回到这里。",
 "只是觉知这一次呼吸，这份活着的本质，感受每一次气息，在身体里流动、穿行。",
 "与你的生命同在，一次一个呼吸。",
 "钟声响起，保持与呼吸同在，直到你再也听不见钟声。",
 "觉察此刻你的感受，带着觉知与心意，过渡到你接下来的活动。",
]

HEIDI_ZH = [
 "这是一段觉察呼吸的禅修。",
 "持续地练习这个禅修，能够培养觉察、专注，与内在的平静。",
 "安住在一个既稳定又舒适的坐姿里，可以坐在椅子上，也可以坐在地上的坐垫上。",
 "如果坐在椅子上，让双脚平放在地面。",
 "去感觉、去感受身体被地面、坐垫或椅子所支撑的部位。",
 "下半身安稳地扎根，脊柱与背部向上挺立，不僵硬，却是挺拔的；双肩，柔和地垂落在身体两侧。",
 "眼睛可以闭上，或是微微下垂。脸部与嘴角，都放松下来。",
 "现在，把注意力转向呼吸。感受身体里的呼吸。",
 "你正在吸气，还是在呼气呢？",
 "看看你是否能够跟随气息，在身体里进进出出。",
 "感受身体随着呼吸，扩张又收缩。",
 "不需要以任何方式去控制或改变呼吸，只是与呼吸同在。",
 "觉察你的心，是否飘向了过去或未来的念头。这是完全正常的，无需评判自己。",
 "只要温柔而坚定地，把注意力带回到呼吸，回到吸气与呼气。",
 "或许带着一份好奇——你在身体的哪个部位，最清晰地感受到呼吸呢？",
 "是空气进入鼻孔的时候，还是胸腔或腹部的起伏？",
 "让你的注意力，安住在身体里最清晰感受到呼吸的地方。",
 "让注意力，安住在呼吸上。",
 "呼吸，是通往当下的锚。",
 "我们无法在过去呼吸，也无法在未来呼吸，我们只能在此刻呼吸。",
 "你可以一次又一次地回到呼吸，把它当作一个家，一个稳定的依靠。",
 "钟声响起，宣告这段禅修即将结束，保持与呼吸同在，直到你再也听不见钟声。",
 "觉察一下此刻你的感受，带着觉知，过渡到你接下来的活动。",
]

# ---------------------------------------------------------------- builders
BELL_LEAD = 4.0   # seconds the bell rings alone before the voice speaks over its tail

def build_clip(chunks, gaps, out_m4a, voice, lead=0.8, tail=2.5, bell_before=None):
    """chunks: list[text]; gaps: silence after each chunk (list, same len).
    bell_before: index of the chunk the bell rings just before ("As the bell
    rings..."), or None. The bell is mixed in after mastering."""
    tempo = 0.96 if voice.startswith("zh") else 0.94
    parts, cursor, bell_raw = [], 0.0, None
    def add(path):
        nonlocal cursor
        parts.append(path); cursor += wav_dur(path)
    leadp = os.path.join(WORK,"lead.wav"); silence(lead, leadp); add(leadp)
    for i, text in enumerate(chunks):
        if bell_before is not None and i == bell_before:
            bell_raw = cursor
            bp = os.path.join(WORK,f"bellgap_{voice}.wav"); silence(BELL_LEAD * tempo, bp); add(bp)
        add(synth(text, voice))
        g = gaps[i] if i < len(gaps) else 0
        if g > 0:
            sp = os.path.join(WORK,f"gap_{voice}_{i}.wav"); silence(g, sp); add(sp)
    tailp = os.path.join(WORK,"tail.wav"); silence(tail, tailp); add(tailp)
    raw = os.path.join(WORK,"raw.wav"); concat_wavs(parts, raw)
    warm = not voice.startswith("zh")          # lighter touch on the say voices
    mastered = os.path.join(WORK,"mastered.wav")
    calm_master(raw, mastered, tempo=tempo, warm=warm)
    mix_bells(mastered, [] if bell_raw is None else [bell_raw / tempo], out_m4a)

def split_pauses(line):
    """Split a script line on its '...' / '……' beats -> list of phrases."""
    bits = re.split(r"\.\.\.|…+", line)
    return [b.strip(" ，,") for b in bits if b.strip(" ，,")]

def build_timeline(sections, out_m4a, voice, closing_bell=True):
    """sections: list of (start_seconds, [lines]). Each section begins at its
    scripted time in the FINAL audio (the slow-down is compensated for), lines
    are spoken with gentle pauses, '...' beats become short pauses, and the
    struck bell closes the practice after the last line."""
    zh = voice.startswith("zh")
    tempo = 0.96 if zh else 0.94
    beat, line_gap = (1.4, 2.6) if zh else (1.6, 2.8)
    parts, cursor = [], 0.0
    def add(path):
        nonlocal cursor
        parts.append(path); cursor += wav_dur(path)
    def pad(seconds, tag):
        if seconds > 0.01:
            sp = os.path.join(WORK, f"tl_{voice}_{tag}.wav"); silence(seconds, sp); add(sp)
    for si, (start, lines) in enumerate(sections):
        target = start * tempo if si else 0.8
        if cursor > target + 0.5:
            print(f"  ! {voice} section {si} overruns its slot by {(cursor-target)/tempo:.1f}s")
        pad(target - cursor, f"s{si}")
        for li, line in enumerate(lines):
            phrases = split_pauses(line)
            for pi, ph in enumerate(phrases):
                add(synth(ph, voice))
                if pi < len(phrases) - 1:
                    pad(beat, f"b{si}_{li}_{pi}")
            if li < len(lines) - 1:
                pad(line_gap, f"l{si}_{li}")
    pad(2.5 * tempo, "prebell")
    bell_at = cursor / tempo
    pad(1.0, "tail")
    raw = os.path.join(WORK, "raw_tl.wav"); concat_wavs(parts, raw)
    mastered = os.path.join(WORK, "mastered_tl.wav")
    calm_master(raw, mastered, tempo=tempo, warm=not zh)
    mix_bells(mastered, [bell_at] if closing_bell else [], out_m4a)

# "Just Sitting" — 10-minute open-awareness practice. (start-seconds, lines)
SITTING_EN = [
 (0, [
  "Sit down and let your weight settle into the cushion or the chair...",
  "Feel your feet resting on the floor, or your knees grounded beneath you... You don't need to hold yourself up with effort. Let the ground carry your weight.",
  "Let your spine lengthen gently, as if your head were resting easily at the top... Drop your shoulders away from your ears... Soften your jaw, and let your tongue rest lightly behind your teeth.",
  "Place your hands in your lap or on your thighs... Keep your eyes softly lowered, resting your gaze on the floor a few feet ahead, staying awake to the room around you.",
  "Take one natural breath in... and let it fall all the way out...",
 ]),
 (105, [
  "Notice the sounds in the room, or outside it... You don't need to shut them out or label them. Let sounds arrive and fade on their own.",
  "Notice the contact of your body with the seat... the air against your skin... the quiet rhythm of breathing happening all by itself.",
  "For this practice, nothing needs to be improved, solved, or achieved. Just sitting is enough.",
 ]),
 (255, [
  "If you notice your mind has drifted off into plans, memories, or commentary, there's no mistake here. That's simply what minds do.",
  "Don't argue with the thought or push it away... Just notice you were thinking, feel the weight of your body again, and come back to the next breath.",
 ]),
 (420, [
  "Nothing special needs to happen right now... No special calm to chase, no finish line to reach.",
  "Just this breath... this posture... this plain, unhurried moment.",
 ]),
 (570, [
  "Begin to notice the room around you again... the light on the floor, the air in the space, the support beneath you.",
  "Take one deeper breath in... and let it go...",
  "When you're ready, gently move your fingers, lift your gaze, and carry this unhurried attention into whatever comes next.",
 ]),
]

SITTING_ZH = [
 (0, [
  "坐下来，让身体的重量，安稳地落在坐垫或椅子上……",
  "感受双脚踏在地面上，或是双膝稳稳地着地……你不需要费力地撑住自己。让大地，承载你的重量。",
  "让脊柱温柔地向上延展，仿佛头部轻松地安放在顶端……双肩放下，远离耳朵……下巴放松，让舌头轻轻地停在牙齿后面。",
  "把双手放在腿上，或大腿上……眼睛柔和地垂下，目光落在前方几步远的地面上，对周围的空间，保持清醒。",
  "自然地吸一口气……然后，让它完全地呼出去……",
 ]),
 (105, [
  "留意房间里，或房间外的声音……你不需要把它们隔绝，也不需要为它们命名。让声音，自己来，自己去。",
  "留意身体与座位的接触……空气轻拂皮肤的感觉……还有呼吸那安静的节奏，它自己在进行着。",
  "在这段时间里，没有什么需要改进、解决或达成。只是坐着，就已足够。",
 ]),
 (255, [
  "如果你发现心念飘到了计划、回忆或评论之中，这里没有错误。这只是心的本性。",
  "不必与念头争辩，也不必把它推开……只要觉察到自己在思考，再次感受身体的重量，然后，回到下一次呼吸。",
 ]),
 (420, [
  "此刻，不需要发生什么特别的事情……没有需要追寻的平静，也没有需要抵达的终点。",
  "只是这一次呼吸……这个坐姿……这个平凡、从容的当下。",
 ]),
 (570, [
  "开始再次留意周围的房间……地面上的光线，空间中的空气，承托着你的支撑。",
  "深深地吸一口气……然后，放下……",
  "当你准备好时，轻轻地动一动手指，抬起目光，把这份从容的觉察，带入接下来的一切。",
 ]),
]

def repace_existing(intro_out, outro_out):
    """Cut the bundled anna track on detected silence and re-place lines tightly."""
    segs = [(0,13.9),(35.81,42.10),(71.53,78.00),(106.84,117.39),(142.24,150.46),
            (177.28,185.54),(212.76,223.64),(248.54,250.33),(283.67,302.68),(319.43,323.47)]
    outro_segs = [(532.43,539.61),(568.00,578.89)]
    def cut(s,e,idx):
        p = os.path.join(WORK,f"seg_{idx}.wav")
        run(["ffmpeg","-y","-ss",f"{s}","-to",f"{e}","-i",SRC_M4A,"-ar",str(SR),"-ac","1",p])
        return p
    # intro: 6s gaps
    parts=[]; leadp=os.path.join(WORK,"lead.wav"); silence(0.6,leadp); parts.append(leadp)
    for i,(s,e) in enumerate(segs):
        parts.append(cut(s,e,i))
        sp=os.path.join(WORK,f"g_{i}.wav"); silence(6.0,sp); parts.append(sp)
    raw=os.path.join(WORK,"raw_intro.wav"); concat_wavs(parts,raw)
    calm_master(raw,intro_out,tempo=1.0,warm=False)
    # outro: 4s gap
    parts=[cut(outro_segs[0][0],outro_segs[0][1],90)]
    sp=os.path.join(WORK,"g_o.wav"); silence(4.0,sp); parts.append(sp)
    parts.append(cut(outro_segs[1][0],outro_segs[1][1],91))
    tp=os.path.join(WORK,"t_o.wav"); silence(2.0,tp); parts.append(tp)
    raw=os.path.join(WORK,"raw_outro.wav"); concat_wavs(parts,raw)
    calm_master(raw,outro_out,tempo=1.0,warm=False)

# ---------------------------------------------------------------- main
VOICES = ["en-f","en-m","zh-f","zh-m"]

def out(name): return os.path.join(OUT, name + ".m4a")
def done(name):
    p = out(name)
    return os.path.exists(p) and dur(p) > 1.0

def gen_original():
    en_lines = parse_timestamped()
    for v in VOICES:
        ip, op = f"original-{v}-intro", f"original-{v}-outro"
        if done(ip) and done(op):
            print("skip", ip, op); continue
        if v == "en-f":
            repace_existing(out(ip), out(op))
        else:
            lines = ORIG_ZH if v.startswith("zh") else en_lines
            intro_lines, outro_lines = lines[:10], lines[10:]
            build_clip(intro_lines, [6.0]*10, out(ip), v, lead=0.6, tail=2.0)
            build_clip(outro_lines, [4.0,0], out(op), v, lead=0.6, tail=2.0)
        print("built", ip, op, round(dur(out(ip)),1), round(dur(out(op)),1))

FULL = os.path.join(WORK, "full")   # un-split recordings
os.makedirs(FULL, exist_ok=True)
def full(name): return os.path.join(FULL, name + ".m4a")

def split_clip(name, from_end, tail=4.0):
    """Split full/<name>.m4a into <name>-intro / -outro in the pause before its closing.
    from_end: which pause, counted back from the last one between two spoken lines
    (1 = before the last line). The long trailing silence is trimmed to `tail` seconds.
    Stream copy, so the voice is not re-encoded."""
    src = full(name)
    log = subprocess.run(["ffmpeg","-hide_banner","-i",src,"-af","silencedetect=noise=-45dB:d=3.5","-f","null","-"],
                         capture_output=True, text=True).stderr
    gaps = [(float(e)-float(d), float(e)) for e, d in
            re.findall(r"silence_end: ([\d.]+) \| silence_duration: ([\d.]+)", log)]
    end = total = dur(src)
    if gaps and gaps[-1][1] > total - 0.2:          # trailing silence
        end = min(total, gaps.pop()[0] + tail)
    q0, q1 = gaps[-from_end]
    run(["ffmpeg","-y","-i",src,"-t",f"{q0 + 2.0:.3f}","-c","copy","-movflags","+faststart",out(name+"-intro")])
    run(["ffmpeg","-y","-ss",f"{q1 - 0.6:.3f}","-i",src,"-t",f"{end - q1 + 0.6:.3f}","-c","copy","-movflags","+faststart",out(name+"-outro")])
    print("split", name, round(dur(out(name+"-intro")),1), "+", round(dur(out(name+"-outro")),1))

def gen_meditation():
    if done("meditation-intro") and done("meditation-outro"):
        print("skip meditation"); return
    if not os.path.exists(BELL): bell_wav()
    for part, lead in (("intro", 0.5), ("outro", 0.1)):
        run(["ffmpeg","-y","-i",BELL,"-af",f"adelay={int(lead*1000)}:all=1","-c:a","aac","-b:a","96k",
             "-movflags","+faststart",out(f"meditation-{part}")])
        print("built", f"meditation-{part}", round(dur(out(f"meditation-{part}")),1))

def gen_plain(session, en_file, zh_list, en_pause, zh_pause):
    en_sents = load_plain(en_file)
    for v in VOICES:
        name = f"{session}-{v}"
        if done(name+"-intro") and done(name+"-outro"): print("skip", name); continue
        if os.path.exists(full(name)): split_clip(name, from_end=2); continue
        zh = v.startswith("zh")
        sents = zh_list if zh else en_sents
        pause = zh_pause if zh else en_pause
        bell_idx = next((i for i,s in enumerate(sents) if ("bell" in s.lower() or "钟声" in s)), None)
        gaps = [pause]*len(sents)
        build_clip(sents, gaps, full(name), v, lead=1.0, tail=8.0, bell_before=bell_idx)
        split_clip(name, from_end=2)              # the closing starts with the bell line

def gen_sitting():
    for v in VOICES:
        name = f"sitting10-{v}"
        if done(name+"-intro") and done(name+"-outro"): print("skip", name); continue
        if not os.path.exists(full(name)):
            build_timeline(SITTING_ZH if v.startswith("zh") else SITTING_EN, full(name), v)
        split_clip(name, from_end=1)

if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    which = args[0] if args else "all"
    if "--force" in sys.argv or which == "bell":
        bell_wav()                                    # always re-render the bell
        print("bell ->", BELL)
    if which == "bell":
        sys.exit(0)
    if "--force" in sys.argv:
        prefixes = ["awareness10","awareness5","sitting10","original"] if which == "all" else [which]
        for pre in prefixes:
            for v in VOICES:
                for suffix in ("", "-intro", "-outro"):
                    p = out(f"{pre}-{v}{suffix}")
                    if os.path.exists(p): os.remove(p)
                if os.path.exists(full(f"{pre}-{v}")): os.remove(full(f"{pre}-{v}"))
    if which in ("all","meditation"): gen_meditation()
    if which == "meditation": sys.exit(0)
    ensure_en_voices()
    if which in ("all","original"): gen_original()
    if which in ("all","awareness10"):
        gen_plain("awareness10","en-Trinh Mai_10 Minute Awareness of Breath.txt",TRINH_ZH,en_pause=10.0,zh_pause=6.5)
    if which in ("all","awareness5"):
        gen_plain("awareness5","en-Heidi_5 Minute Awareness of Breath.txt",HEIDI_ZH,en_pause=6.0,zh_pause=4.2)
    if which in ("all","sitting10"): gen_sitting()
    print("DONE")
