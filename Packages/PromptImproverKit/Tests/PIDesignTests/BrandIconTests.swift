import AppKit
import SwiftUI
import Testing
@testable import PIDesign

struct BrandIconTests {
    @Test func vectorArtworkIsPresentAndVisibleAtMenuAndChipSizes() throws {
        for mark in EBrandMark.allCases {
            let image = try #require(mark.image)
            #expect(image.size.width == image.size.height)
            for size: CGFloat in [14, 18] {
                for scale: CGFloat in [1, 2] {
                    let renderer = ImageRenderer(content: EBrandIcon(mark, size: size))
                    renderer.scale = scale
                    let raster = try #require(renderer.cgImage)
                    #expect(raster.width == Int(size * scale))
                    #expect(raster.height == raster.width)
                    let pixels = NSBitmapImageRep(cgImage: raster)
                    var visible = 0
                    for y in 0..<pixels.pixelsHigh {
                        for x in 0..<pixels.pixelsWide {
                            if let color = pixels.colorAt(x: x, y: y), color.alphaComponent > 0.3 {
                                visible += 1
                            }
                        }
                    }
                    #expect(visible > raster.width * raster.height / 10, "\(mark) @ \(size), \(scale)x")
                }
            }
        }
    }

    @Test func providerLabelsKeepTheSameWidthWhenSelected() throws {
        let options: [EBrandMark] = [.anthropic, .openai]
        var sizes: [CGSize] = []
        for selected in options {
            for scheme in [ColorScheme.light, .dark] {
                let control = EChoiceChips("Provider", options: options, selection: .constant(selected),
                                           brand: { $0 }, title: { $0 == .openai ? "OpenAI" : "Anthropic" })
                    .environment(\.colorScheme, scheme)
                sizes.append(NSHostingView(rootView: control).fittingSize)
            }
        }
        let first = try #require(sizes.first)
        #expect(sizes.allSatisfy { $0 == first })
        #expect(first.width < 260 && first.height <= 36)
    }
}
