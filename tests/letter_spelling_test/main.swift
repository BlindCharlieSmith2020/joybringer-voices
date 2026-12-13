import Foundation

private var failures = 0

func check(_ name: String, _ got: String, _ want: String) {
    if got == want {
        print("ok   \(name): \"\(got)\"")
    } else {
        print("FAIL \(name): got \"\(got)\" want \"\(want)\"")
        failures += 1
    }
}

check("silent letters", LetterSpelling.expand("knight"), "kay en eye gee aitch tee")
check("capital letters", LetterSpelling.expand("ABC"), "ay bee see")
check("word spacing", LetterSpelling.expand("a b"), "ay bee")
check("punctuation", LetterSpelling.expand("Hi!"), "aitch eye!")
check("digits remain", LetterSpelling.expand("A1"), "ay 1")
check("macron letters", LetterSpelling.expand("Māori"), "em ay oh ar eye")
check("empty", LetterSpelling.expand("   "), "")

// Letter sounds: every letter, including silent ones.
check("sounds cat", LetterSounds.expand("cat", natural: false), "cuh a tuh")
check("sounds cake literal", LetterSounds.expand("cake", natural: false), "cuh a kuh eh")
check("sounds ship literal", LetterSounds.expand("ship", natural: false), "suh huh ih puh")
check("sounds knight literal", LetterSounds.expand("knight", natural: false), "kuh nuh ih guh huh tuh")
check("sounds punctuation", LetterSounds.expand("Hi!", natural: false), "huh ih!")
check("sounds digits", LetterSounds.expand("A1", natural: false), "a 1")

// Letter sounds: natural phonics groups, silent letters quiet.
check("natural cat", LetterSounds.expand("cat", natural: true), "cuh a tuh")
check("natural cake", LetterSounds.expand("cake", natural: true), "cuh ay kuh")
check("natural ship", LetterSounds.expand("ship", natural: true), "shuh ih puh")
check("natural knight", LetterSounds.expand("knight", natural: true), "nuh eye tuh")
check("natural city", LetterSounds.expand("city", natural: true), "suh ih tuh ee")
check("natural phone", LetterSounds.expand("phone", natural: true), "fuh oh nuh")
check("natural two words", LetterSounds.expand("fish and chips", natural: true), "fuh ih shuh a nuh duh chuh ih puh suh")

exit(failures == 0 ? 0 : 1)
