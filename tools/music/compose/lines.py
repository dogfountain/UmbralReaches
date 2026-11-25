"""The voices of the score: composed plainchant and solo-voice lines, one set per piece, in that piece's own mode (degrees; (deg, beats, vel, alt),
0 is the leading tone below the tonic). Chants are syllabic and stepwise, a fifth or a sixth in compass, with a fall to a cadence; the solo-voice
lines are longer breaths with leaps. They are written to leave room: a line is 12-20 beats, never constant, and each piece's sets differ in
contour (Hearthward turns upward and settles; the Peal falls from the octave like a sequence; Aurel leaps by the tritone; the Ending rises by the
major triad), so the score has voices of its own and not three generic tunes. `get(owner, key)` falls back to the generic line `key` of GENERIC."""

GENERIC = {
    "a": [(1, 2), (1, 1), (2, 2), (3, 1), (2, 1), (1, 2), (0, 4)],
    "b": [(5, 2), (5, 1), (6, 1), (5, 2), (4, 1), (3, 2), (2, 1), (1, 4)],
    "c": [(1, 2), (2, 1, 0, -1), (1, 1), (0, 2), (1, 1), (2, 2, 0, -1), (1, 4)],
}

LINES = {
    # --- the suites --------------------------------------------------------------------------------------------------------------------
    "hearthward": {      # D dorian: warm, turning upward and settling (the evening office of a small chapel)
        "a": [(5, 2), (5, 1), (6, 1), (5, 2), (3, 2), (4, 1), (3, 1), (2, 2), (1, 4)],
        "b": [(3, 2), (2, 1), (1, 2), (0, 2), (1, 2), (2, 1), (3, 1), (5, 4)],
        "c": [(8, 2), (7, 1), (6, 1), (5, 3), (3, 2), (5, 1), (4, 1), (3, 2), (1, 4)],
        "va": [(5, 3), (6, 2), (8, 3), (7, 2), (5, 2), (6, 2), (5, 6)],
        "vb": [(3, 3), (5, 2), (6, 2), (5, 2), (3, 2), (2, 2), (1, 6)]},
    "peal": {            # A aeolian: falling from the octave like a sequence, a bell's decay
        "a": [(8, 2), (7, 1), (8, 1), (6, 2), (5, 2), (6, 1), (5, 1), (3, 2), (1, 4)],
        "b": [(1, 2), (1, 1), (2, 1), (3, 2), (5, 2), (4, 1), (3, 1), (2, 2), (1, 4)],
        "c": [(5, 3), (4, 1), (3, 2), (2, 2), (3, 1), (2, 1), (1, 4)],
        "va": [(8, 3), (7, 2), (5, 3), (6, 2), (5, 2), (3, 6)],
        "vb": [(5, 3), (8, 3), (7, 2), (6, 2), (5, 6)]},
    "aurel": {           # D with its fourth gone sharp: leaps by the tritone, never settling where it should
        "a": [(1, 2), (4, 2), (3, 1), (2, 1), (1, 2), (2, 2), (1, 4)],
        "b": [(5, 2), (4, 2), (5, 1), (6, 1), (5, 2), (4, 1), (3, 1), (1, 5)],
        "c": [(1, 3), (4, 1), (1, 2), (0, 2), (4, 2), (3, 1), (1, 5)],
        "va": [(5, 4), (4, 2), (5, 2), (3, 3), (1, 5)],
        "vb": [(1, 3), (4, 3), (3, 2), (6, 2), (5, 6)]},
    "ending": {          # D major: the wrong note put right: rising by the triad, resolving upward
        "a": [(1, 2), (3, 2), (5, 2), (8, 3), (7, 1), (5, 2), (3, 2), (1, 4)],
        "b": [(5, 2), (6, 2), (5, 1), (3, 1), (2, 2), (1, 4)],
        "c": [(3, 2), (5, 2), (6, 2), (5, 2), (3, 1), (2, 1), (1, 4)],
        "va": [(3, 3), (5, 3), (8, 4), (7, 2), (5, 6)],
        "vb": [(1, 3), (3, 2), (5, 2), (6, 2), (5, 2), (8, 6)]},
    # --- the regions (all in D but the moor in A: one tonic under every layer the director can stack) ----------------------------------
    "region_thornwood": {"a": [(1, 2), (2, 1), (1, 1), (0, 2), (1, 2), (5, 3), (4, 1), (2, 1), (1, 4)], "c": [(1, 3), (2, 2), (1, 2), (0, 3), (1, 4)]},
    "region_fen": {"a": [(5, 4), (3, 2), (4, 2), (2, 4), (1, 6)]},
    "region_moor": {"b": [(5, 3), (5, 1), (6, 2), (5, 2), (3, 2), (4, 1), (3, 1), (1, 4)], "a": [(1, 2), (2, 1), (3, 2), (5, 3), (3, 1), (2, 2), (1, 4)]},
    "region_downs": {"b": [(1, 2), (5, 2), (8, 3), (7, 1), (5, 2), (6, 2), (5, 4)], "a": [(5, 2), (6, 2), (8, 2), (7, 2), (5, 2), (3, 2), (1, 4)]},
    "region_rift": {"c": [(1, 3), (2, 2), (1, 2), (5, 2), (4, 4)], "a": [(1, 4), (2, 2), (1, 2), (0, 2), (1, 6)]},
    "region_ossuary": {"c": [(1, 2), (2, 1), (3, 1), (2, 2), (1, 2), (0, 2), (1, 4)], "a": [(3, 2), (2, 1), (1, 1), (2, 2), (1, 2), (0, 4)]},
    "region_heights": {"b": [(5, 3), (8, 3), (7, 2), (5, 2), (6, 2), (5, 4)]},
    "region_salt": {},
    "interior_hall": {"v": [(5, 3), (6, 2), (8, 3), (7, 2), (5, 2), (3, 6)]},
    "interior_crypt": {"c": [(1, 3), (2, 1, 0, -1), (1, 2), (0, 3), (1, 5)]},
    # --- the bosses --------------------------------------------------------------------------------------------------------------------
    "boss_thornwarden": {"a": [(1, 2), (1, 1), (2, 1), (1, 2), (5, 3), (4, 1), (2, 1), (1, 4)], "c": [(1, 3), (2, 1), (1, 2), (0, 2), (1, 3)]},
    "boss_bone_abbot": {"a": [(1, 2), (1, 1), (2, 1), (3, 2), (2, 1), (1, 1), (0, 2), (1, 4)], "b": [(5, 2), (4, 1), (3, 1), (2, 2), (1, 2), (0, 2), (1, 4)],
                        "c": [(1, 3), (2, 1), (3, 2), (2, 1), (1, 1), (2, 2), (1, 4)]},
    "boss_ascended_warden": {"a": [(1, 2), (4, 2), (3, 1), (2, 1), (1, 2), (4, 2), (1, 4)], "b": [(5, 2), (4, 1), (5, 1), (6, 2), (5, 2), (4, 2), (1, 4)]},
    "boss_r37_anchoress": {"c": [(1, 2), (2, 1), (1, 1), (5, 2), (4, 1), (3, 1), (2, 2), (1, 4)]},
    "boss_r37_hierarch": {"a": [(1, 3), (1, 1), (2, 2), (1, 2), (0, 2), (1, 4)], "b": [(5, 3), (4, 1), (3, 2), (2, 2), (1, 2), (0, 4)], "c": [(1, 3), (2, 2), (1, 2), (3, 2), (2, 2), (1, 5)]},
}


def get(owner, key):
    """The line `key` for the piece `owner` (its own composed line, else the generic one)."""
    return LINES.get(owner, {}).get(key) or GENERIC[key]
