using System;
using System.Collections.Generic;
using Godot;

/// <summary>Shared-stream speech segmentation. Rollover chunks retain one turn identity.</summary>
public partial class TeacherVoiceActivity : RefCounted
{
    private const int Rate = 16000;
    private const int PreRoll = Rate / 5;
    private const int SegmentSamples = Rate * 30;
    private const int MinimumSpeech = Rate / 8;
    private const int SilenceSamples = Rate * 2;
    private readonly Queue<short> preRoll = new();
    private readonly List<short> turn = new(SegmentSamples);
    private readonly MicrophoneCaptureCore processor = new();
    private int onset, silence, spokenSamples, segment;
    private long turnId;
    private bool speaking, explicitTurn;
    private bool natural, awaitingSilence;
    // Explicit native ownership for GDScript services that survive until exit.
    public void Release() => Dispose();
    public void ConfigureNatural() { natural = true; Reset(); }
    public void Reset()
    {
        preRoll.Clear(); turn.Clear(); processor.Reset();
        onset = silence = spokenSamples = segment = 0; speaking = explicitTurn = awaitingSilence = false;
    }
    public Godot.Collections.Dictionary BeginExplicitTurn()
    {
        Reset(); speaking = explicitTurn = true; turnId++;
        return new Godot.Collections.Dictionary { ["onset"] = true, ["speaking"] = true, ["turn_id"] = turnId };
    }
    // Compatibility for fixtures. Playback never increases the input threshold.
    public Godot.Collections.Dictionary Push(Vector2[] frames, double inputRate, float sensitivity, bool otherAudio)
    {
        using var data = processor.Process(frames, inputRate, sensitivity, false);
        if (!data.ContainsKey("pcm")) return new Godot.Collections.Dictionary();
        return PushPcm(data["pcm"].AsByteArray(), data["speech"].AsBool());
    }
    public Godot.Collections.Dictionary PushPcm(byte[] pcm, bool voiceDetected)
    {
        var result = new Godot.Collections.Dictionary();
        if (pcm.Length == 0 || pcm.Length % 2 != 0 || pcm.Length > Rate * 2) return result;
        int count = pcm.Length / 2;
        if (awaitingSilence)
        {
            silence = voiceDetected ? 0 : silence + count;
            if (silence >= Rate * 3 / 2) { awaitingSilence = false; silence = 0; }
            return result;
        }
        onset = voiceDetected ? onset + count : 0;
        if (!speaking && onset >= Rate * 6 / 100)
        {
            speaking = true; turnId++; segment = spokenSamples = silence = 0;
            turn.AddRange(preRoll); preRoll.Clear(); result["onset"] = true;
        }
        for (int i = 0; i < count; i++)
        {
            short sample = (short)(pcm[i * 2] | pcm[i * 2 + 1] << 8);
            if (speaking) { if (!natural || turn.Count < SegmentSamples) turn.Add(sample); }
            else { if (preRoll.Count >= PreRoll) preRoll.Dequeue(); preRoll.Enqueue(sample); }
        }
        if (speaking)
        {
            if (voiceDetected) { spokenSamples += count; silence = 0; }
            else silence += count;
            if (!explicitTurn && silence >= (natural ? Rate * 3 / 2 : SilenceSamples)) return Finish(result);
            if (turn.Count >= SegmentSamples)
            {
                if (natural)
                {
                    Finish(result);
                    result["limit_reached"] = true;
                    awaitingSilence = true;
                    return result;
                }
                result["audio"] = Bytes(turn.Count); result["continued"] = true;
                result["segment"] = segment++; result["turn_id"] = turnId; turn.Clear();
            }
        }
        result["speaking"] = speaking; result["turn_id"] = turnId; return result;
    }
    public Godot.Collections.Dictionary Flush()
    {
        return speaking ? Finish(new Godot.Collections.Dictionary()) : new Godot.Collections.Dictionary();
    }
    // A deliberate release is an authorization boundary, not a VAD trim.
    public Godot.Collections.Dictionary FlushAuthorized()
    {
        return speaking ? Finish(new Godot.Collections.Dictionary(), true) : new Godot.Collections.Dictionary();
    }
    public bool WaitingForSilence() => awaitingSilence;
    private Godot.Collections.Dictionary Finish(Godot.Collections.Dictionary result, bool preserveTail = false)
    {
        // VAD controls when a turn ends; it is not reliable enough to erase
        // low-energy syllables from the submitted recording. Preserve every
        // authorized sample, including the already-captured silence window.
        int count = turn.Count;
        result["captured_samples"] = turn.Count;
        result["submitted_samples"] = count;
        result["trimmed_samples"] = turn.Count - count;
        result["vad_silence_samples"] = silence;
        result["explicit_turn"] = explicitTurn;
        result["release_flush"] = preserveTail;
        var pcm = Bytes(count);
        bool validExplicit = false;
        if (explicitTurn)
        {
            using var stats = processor.InspectPcm16(pcm);
            validExplicit = stats["has_signal"].AsBool();
        }
        if (validExplicit || (!explicitTurn && spokenSamples >= MinimumSpeech) || segment > 0)
        {
            result["audio"] = pcm; result["continued"] = false;
            result["turn_id"] = turnId; result["segment"] = segment;
            result["speech_seconds"] = (double)spokenSamples / Rate;
        }
        else
        {
            // End an onset that was only a brief click/cough as well. The router
            // must release its listening/interrupt state without transcribing it.
            result["audio"] = Array.Empty<byte>(); result["continued"] = false;
            result["turn_id"] = turnId; result["segment"] = segment;
            result["discarded"] = true;
        }
        turn.Clear(); preRoll.Clear(); onset = silence = spokenSamples = segment = 0; speaking = explicitTurn = false;
        result["speaking"] = false; return result;
    }
    private byte[] Bytes(int count)
    {
        var bytes = new byte[count * 2];
        for (int i = 0; i < count; i++) { bytes[2 * i] = (byte)turn[i]; bytes[2 * i + 1] = (byte)(turn[i] >> 8); }
        return bytes;
    }
}
