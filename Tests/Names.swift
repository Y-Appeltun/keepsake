// Checks the reading of names on a made-up library file: Names FILE
import Foundation
@main struct Names { static func main() {
    let r = PeopleNames.read(CommandLine.arguments[1]); let ok = r.people == ["A1": ["Sam"], "A2": ["Sam", "Lee"]] && r.smile["A1"] == 1 && r.smile["A2"] == 0.5 && r.edited == ["A2"] && r.faces["A2"]!.named == ["Sam": 0.1, "Lee": 0.3] && r.faces["A2"]!.top == 0.3 && r.faces["A3"]!.count == 1
    let none = PeopleNames.read("/nowhere/Photos.sqlite"); print(ok && none.people.isEmpty ? "ALL GOOD" : "FAILED \(r)")
} }
