import Testing

/// Keep regression tests linked to the original issue tracker. Testing
/// requires a literal for the factory method and allows editing the URL.
enum Upstream {
    private static func report(_ kind: String, _ number: Int) -> Bug {
        var bug = Bug.bug("https://github.com/VictorKildahl/cra")
        bug.url = bug.url.map { "\($0)/\(kind)/\(number)" }
        return bug
    }

    static func issue(_ number: Int) -> Bug { report("issues", number) }
    static func discussion(_ number: Int) -> Bug { report("discussions", number) }
}
