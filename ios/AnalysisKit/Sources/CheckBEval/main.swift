import Foundation
import AnalysisKit

// Usage: swift run check-b-eval <images dir> [--no-save]
// <images dir> holds labels.csv, replay/, and results/. No Gemini or Firebase credentials needed.
let args = CommandLine.arguments
guard args.count >= 2 else { print("usage: CheckBEval <testdata/images dir> [--no-save]"); exit(2) }
let dir = URL(fileURLWithPath: args[1], isDirectory: true)
let save = !args.contains("--no-save")

do {
    let csv = try String(contentsOf: dir.appendingPathComponent("labels.csv"), encoding: .utf8)
    let labels = try LabelsCSV.parse(csv)
    let scores = CheckB.score(labels: labels, replayDir: dir)
    let missing = scores.filter { !$0.responseFound }.map(\.label.photoId)

    let day = ISO8601DateFormatter().string(from: Date()).prefix(10)
    var report = "# Check B: image identification from replay (\(day))\n\n"
    report += "Command: `./scripts/run_image_eval.sh`\n"
    report += "Inputs: labels.csv (Claire's ground truth) vs replay/*.json. Packaged size tolerance: "
    report += "\(CheckB.packagedSizeToleranceMl) mL (assumption, pending Claire). Packaged ABV: exact.\n\n"
    report += CheckB.report(scores)
    if !missing.isEmpty { report += "\nNo replay file for: \(missing.joined(separator: ", ")). The eval is incomplete.\n" }
    print(report)

    if save {
        let results = dir.appendingPathComponent("results")
        try FileManager.default.createDirectory(at: results, withIntermediateDirectories: true)
        let file = results.appendingPathComponent("check_b_\(day).md")
        try report.write(to: file, atomically: true, encoding: .utf8)
        print("Saved: \(file.path)")
    }
    exit(missing.isEmpty ? 0 : 1)
} catch {
    print("check B could not run: \(error)")
    exit(2)
}
