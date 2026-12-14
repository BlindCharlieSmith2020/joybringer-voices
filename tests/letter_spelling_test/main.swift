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

// Silent letters pronounced: whole words, silent letters sounded.
// Charlie's examples first: kknight, doubbt, kknocckk, cowgh.
check("silent knight", SilentLetters.expand("knight"), "kuhnyguht")
check("silent doubt", SilentLetters.expand("doubt"), "dowbuht")
check("silent knock", SilentLetters.expand("knock"), "kuhnok-kuh")
check("silent cough", SilentLetters.expand("cough"), "cowguh")
check("silent cake", SilentLetters.expand("cake"), "caykeh")
check("silent lamb", SilentLetters.expand("lamb"), "lambuh")
check("silent write", SilentLetters.expand("write"), "wuhryteh")
check("silent gnome", SilentLetters.expand("gnome"), "guhnohmeh")
check("silent castle", SilentLetters.expand("castle"), "casuhtuhl")
check("silent listen", SilentLetters.expand("listen"), "lisuhten")
check("silent doubled", SilentLetters.expand("hello"), "hel-lo")
check("silent doubled s", SilentLetters.expand("miss"), "mis-s")
check("silent watch", SilentLetters.expand("watch"), "watuhch")
check("silent judge", SilentLetters.expand("judge"), "juduhj")
check("silent ghost", SilentLetters.expand("ghost"), "guhost")
check("silent hymn", SilentLetters.expand("hymn"), "himnuh")
check("silent debt", SilentLetters.expand("debt"), "debuht")
check("silent walk", SilentLetters.expand("walk"), "wawlk")
check("silent table", SilentLetters.expand("table"), "tabuhl")
check("silent plain word", SilentLetters.expand("cat"), "cat")
check("silent please", SilentLetters.expand("please"), "pleez")
check("silent Please", SilentLetters.expand("Please"), "Pleez")
check("silent PLEASE", SilentLetters.expand("PLEASE"), "Pleez")
check("silent capital", SilentLetters.expand("Knight"), "Kuhnyguht")
check("silent sentence", SilentLetters.expand("The knight, in doubt!"), "Thuh eh kuhnyguht, in dowbuht!")
// Every letter pronounced, even non-silent ones (Charlie: zoom zo-ohm,
// door doe-ohr, coffee coff-fee).
check("every zoom", SilentLetters.expand("zoom"), "zoh-om")
check("every door", SilentLetters.expand("door"), "doh-or")
check("every coffee", SilentLetters.expand("coffee"), "cof-fee-e")
check("every book", SilentLetters.expand("book"), "boh-ok")
check("every see", SilentLetters.expand("see"), "see-e")
check("every boat", SilentLetters.expand("boat"), "boh-at")
check("every rain", SilentLetters.expand("rain"), "ray-ihn")
check("every blue", SilentLetters.expand("blue"), "bloo-eh")
check("every queue exception", SilentLetters.expand("queue"), "kyooeh")
check("every letter", SilentLetters.expand("letter"), "let-ter")
check("every day", SilentLetters.expand("day"), "day-ee")
check("every low", SilentLetters.expand("low"), "low-wuh")
check("every pie", SilentLetters.expand("pie"), "py-ee")
check("silent digits", SilentLetters.expand("A1"), "A 1")
check("silent empty", SilentLetters.expand("   "), "")

exit(failures == 0 ? 0 : 1)
