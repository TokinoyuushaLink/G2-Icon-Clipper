import AppKit
import SwiftUI
import Foundation

struct IconClipper {

    @discardableResult
    static func shell(_ command: String) -> String {
        let task = Process()
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        task.arguments = ["-c", command]
        task.launchPath = "/bin/bash"
        task.launch()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - Entry Point

    static func main() {
        let args = CommandLine.arguments

        if args.count == 2 && (args[1] == "--help" || args[1] == "-h") {
            printUsage()
            exit(0)
        }

        if args.count >= 2 {
            runPipelineMode(args: args)
        } else {
            runInteractiveMode()
        }
    }

    // MARK: - Usage

    static func printUsage() {
        print("""
        iconcli — macOS icon generator (icns / iconset / png)

        USAGE (interactive)
          iconcli

        USAGE (pipeline)
          iconcli <input> [output] [size] [corner]

          input   Path to source image (PNG / JPG / WebP), must be square
          output  Output path (default: <input>_cropped.png)
          size    Logical icon size in points, e.g. 512 (default: 512)
          corner  Corner radius factor 0.0–0.5 (default: 0.225, Apple style)
                    0.0 = no rounding   0.5 = full circle

        EXAMPLES
          iconcli logo.png
          iconcli logo.png out.png 512 0.225
          iconcli logo.png circle.png 512 0.5
        """)
    }

    // MARK: - Pipeline Mode

    static func runPipelineMode(args: [String]) {
        let inputPath    = args[1]
        let outputPath   = args.count > 2 ? args[2]
                         : (inputPath as NSString).deletingPathExtension + "_cropped.png"
        let size         = args.count > 3 ? Double(args[3]) ?? 512.0 : 512.0
        let cornerFactor = args.count > 4 ? Double(args[4]) ?? 0.225 : 0.225

        guard FileManager.default.fileExists(atPath: inputPath) else {
            printErr("File not found: \(inputPath)")
            exit(1)
        }

        processSingleImage(inputPath: inputPath, outputPath: outputPath,
                           size: size, cornerFactor: cornerFactor)
        print(outputPath)
    }

    // MARK: - Interactive Mode

    static func runInteractiveMode() {
        print("=== iconcli — macOS Icon Generator ===\n")

        let inputPath = promptFile()
        print()
        let cornerFactor = promptCorner()
        print()
        let outputType = promptOutputType()

        let fileURL = URL(fileURLWithPath: inputPath)
        let dir     = fileURL.deletingLastPathComponent().path
        let stem    = fileURL.deletingPathExtension().lastPathComponent

        let iconsetDir = "\(dir)/\(stem).iconset"
        let icnsPath   = "\(dir)/\(stem).icns"
        let pngPath    = "\(dir)/\(stem)_rounded.png"

        print("\nRendering...")
        try? FileManager.default.createDirectory(atPath: iconsetDir,
                                                 withIntermediateDirectories: true)
        for sz in [16, 32, 128, 256, 512] {
            processSingleImage(inputPath: inputPath,
                               outputPath: "\(iconsetDir)/icon_\(sz)x\(sz).png",
                               size: Double(sz), cornerFactor: cornerFactor)
            processSingleImage(inputPath: inputPath,
                               outputPath: "\(iconsetDir)/icon_\(sz)x\(sz)@2x.png",
                               size: Double(sz * 2), cornerFactor: cornerFactor)
        }

        let maxPng = "\(iconsetDir)/icon_512x512@2x.png"

        print("\nOutput:\n")
        switch outputType {
        case 1:
            buildIcns(iconsetDir: iconsetDir, icnsPath: icnsPath)
            try? FileManager.default.removeItem(atPath: iconsetDir)
            print("  \(icnsPath)")
        case 2:
            try? FileManager.default.copyItem(atPath: maxPng, toPath: pngPath)
            try? FileManager.default.removeItem(atPath: iconsetDir)
            print("  \(pngPath)")
        case 3:
            print("  \(iconsetDir)/")
        default:
            try? FileManager.default.copyItem(atPath: maxPng, toPath: pngPath)
            buildIcns(iconsetDir: iconsetDir, icnsPath: icnsPath)
            print("  \(icnsPath)")
            print("  \(pngPath)")
            print("  \(iconsetDir)/")
        }
    }

    // MARK: - Prompts

    static func promptFile() -> String {
        while true {
            print("Source image (drag & drop or type path): ", terminator: "")
            fflush(stdout)
            guard let raw = readLine() else { continue }
            let path = sanitizePath(raw)
            if FileManager.default.fileExists(atPath: path) { return path }
            printErr("File not found, try again.")
        }
    }

    static func promptCorner() -> Double {
        print("Corner style:")
        print("  1) Apple rounded (0.225)  [default]")
        print("  2) No rounding   (0.0)")
        print("  3) Full circle   (0.5)")
        print("  4) Custom value")
        while true {
            print("Choice [1]: ", terminator: "")
            fflush(stdout)
            switch readLine()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" {
            case "", "1": return 0.225
            case "2":     return 0.0
            case "3":     return 0.5
            case "4":
                print("Enter value (0.0 – 0.5): ", terminator: "")
                fflush(stdout)
                if let s = readLine(), let v = Double(s), v >= 0.0 && v <= 0.5 { return v }
                printErr("Must be between 0.0 and 0.5.")
            default:
                printErr("Enter 1–4.")
            }
        }
    }

    static func promptOutputType() -> Int {
        print("Output format:")
        print("  1) .icns only")
        print("  2) .png preview only  (1024×1024)")
        print("  3) .iconset folder only")
        print("  4) All of the above   [default]")
        while true {
            print("Choice [3]: ", terminator: "")
            fflush(stdout)
            let s = readLine()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if s.isEmpty { return 3 }
            if let n = Int(s), n >= 1 && n <= 4 { return n }
            printErr("Enter 1–4.")
        }
    }

    // MARK: - Helpers

    static func sanitizePath(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
           .replacingOccurrences(of: "'", with: "")
           .replacingOccurrences(of: "\"", with: "")
    }

    static func buildIcns(iconsetDir: String, icnsPath: String) {
        try? FileManager.default.removeItem(atPath: icnsPath)
        _ = shell("iconutil -c icns \"\(iconsetDir)\" -o \"\(icnsPath)\"")
    }

    static func printErr(_ msg: String) {
        fputs("  \(msg)\n", stderr)
    }

    // MARK: - Core Render Algorithm (unchanged)

    static func processSingleImage(inputPath: String, outputPath: String,
                                   size: Double, cornerFactor: Double) {
        guard let image = NSImage(contentsOfFile: inputPath) else {
            printErr("Cannot load image: \(inputPath)")
            exit(1)
        }

        let rep0  = image.bestRepresentation(for: .zero, context: nil, hints: nil)
        let origW = rep0?.pixelsWide ?? Int(image.size.width)
        let origH = rep0?.pixelsHigh ?? Int(image.size.height)

        guard origW == origH else {
            printErr("Image must be square (got \(origW)×\(origH)).")
            exit(1)
        }

        let finalPixel = outputPath.contains("@2x") ? size * 2 : size

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(finalPixel), pixelsHigh: Int(finalPixel),
            bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

        let padding      = finalPixel * 0.10
        let contentSize  = finalPixel - padding * 2
        let cornerRadius = contentSize * cornerFactor
        let rect         = CGRect(x: padding, y: padding,
                                  width: contentSize, height: contentSize)

        if cornerFactor > 0 {
            let cgPath = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .path(in: rect).cgPath
            NSBezierPath(cgPath: cgPath).addClip()
        }

        image.draw(in: rect, from: .zero, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()

        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: outputPath))
        }
    }
}

IconClipper.main()
