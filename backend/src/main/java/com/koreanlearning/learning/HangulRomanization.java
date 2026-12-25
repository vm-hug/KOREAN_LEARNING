package com.koreanlearning.learning;

public final class HangulRomanization {
    private static final int FIRST = 0xAC00;
    private static final int LAST = 0xD7A3;
    private static final int VOWELS = 21;
    private static final int CODAS = 28;
    private static final int SILENT_ONSET = 11;

    private static final String[] ONSET = {
            "g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss",
            "", "j", "jj", "ch", "k", "t", "p", "h"
    };
    private static final String[] VOWEL = {
            "a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae",
            "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i"
    };
    private static final String[] CODA = {
            "", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l",
            "p", "l", "m", "p", "p", "t", "t", "ng", "t", "t", "k", "t", "p", "t"
    };
    // Before a vowel, the final consonant can move to the next syllable.
    private static final String[] LINK = {
            "", "g", "kk", "s", "n", "j", "n", "d", "r", "g", "m", "b", "s", "t",
            "p", "r", "m", "b", "s", "s", "ss", "", "j", "ch", "k", "t", "p", ""
    };
    private static final String[] REMAINDER = {
            "", "", "", "k", "", "n", "", "", "", "l", "l", "l", "l", "l",
            "l", "", "", "", "p", "", "", "ng", "", "", "", "", "", ""
    };

    private HangulRomanization() {}

    public static String syllables(String value) {
        if (value == null || value.isBlank()) return "";
        String normalized = WordSuggestion.normalize(value);
        var output = new StringBuilder();
        String linkedOnset = null;
        boolean previousHangul = false;
        for (int index = 0; index < normalized.length(); index++) {
            char part = normalized.charAt(index);
            if (!syllable(part)) {
                output.append(part);
                previousHangul = false;
                continue;
            }
            if (previousHangul) output.append('-');
            int syllable = part - FIRST;
            int vowel = syllable / CODAS % VOWELS;
            int coda = syllable % CODAS;
            output.append(linkedOnset == null ? ONSET[onset(part)] : linkedOnset).append(VOWEL[vowel]);
            linkedOnset = null;
            char next = index + 1 < normalized.length() ? normalized.charAt(index + 1) : 0;
            String ending = CODA[coda];
            int nextOnset = syllable(next) ? onset(next) : -1;
            if (coda != 0 && nextOnset == SILENT_ONSET) {
                linkedOnset = LINK[coda];
                if ((coda == 7 || coda == 25) && (next - FIRST) / CODAS % VOWELS == 20) {
                    linkedOnset = coda == 7 ? "j" : "ch";
                }
                ending = REMAINDER[coda];
            } else if (coda == 6 || coda == 15 || coda == 27) {
                linkedOnset = switch (nextOnset) {
                    case 0 -> "k";
                    case 3 -> "t";
                    case 12 -> "ch";
                    default -> null;
                };
                if (linkedOnset != null && coda == 27) ending = "";
            }
            if (nextOnset == 2 || nextOnset == 6) {
                ending = switch (ending) {
                    case "k" -> "ng";
                    case "t" -> "n";
                    case "p" -> "m";
                    default -> ending;
                };
            }
            output.append(ending);
            previousHangul = true;
        }
        return output.toString();
    }

    private static int onset(char syllable) {
        return (syllable - FIRST) / (VOWELS * CODAS);
    }

    private static boolean syllable(char value) {
        return value >= FIRST && value <= LAST;
    }
}
