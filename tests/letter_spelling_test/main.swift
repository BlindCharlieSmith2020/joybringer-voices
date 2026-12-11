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

exit(failures == 0 ? 0 : 1)
