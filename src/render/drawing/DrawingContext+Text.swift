//
//  DrawingContext+Text.swift
//  sk-radio-clock
//
//  Created by Gary J.H. Atkinson on 2026-10-08.
//  Copyright © 2026 Stinky Kitten Ltd. All rights reserved.
//

extension DrawingContext {
  @discardableResult
  mutating func drawGlyph<F: Font>(
    _ glyph: Glyph<F>,
    atPen pen: PixelPoint,
    color: PixelColor32,
    clippedTo clipFrame: PixelRect? = nil
  ) -> PixelPoint {
    guard checkDeadline() else { return pen }

    F.withCoverage(for: glyph) { pixelValues in
      for glyphY in 0..<glyph.height {
        let y = pen.y + glyph.top + glyphY
        guard y >= 0, y < contextSize.height else { continue }
        if let clipFrame, y < clipFrame.minY || y >= clipFrame.maxY { continue }

        let coverageOffset = glyphY * glyph.width
        let rowOffset = y * contextSize.width
        for glyphX in 0..<glyph.width {
          let coverage = pixelValues[coverageOffset + glyphX]
          guard coverage != 0 else { continue }

          let x = pen.x + glyph.left + glyphX
          guard x >= 0, x < contextSize.width else { continue }
          if let clipFrame, x < clipFrame.minX || x >= clipFrame.maxX { continue }
          paintCoveragePixel(at: rowOffset + x, to: color, coverage: coverage)
        }
      }
    }

    return PixelPoint(x: pen.x + glyph.advance, y: pen.y)
  }
}

extension DrawingContext {
  @discardableResult
  mutating func drawString<F: Font>(
    _ text: StaticString,
    font: F.Type,
    atPen initialPen: PixelPoint,
    color: PixelColor32,
    clippedTo clipFrame: PixelRect? = nil
  ) -> PixelPoint {
    var pen = initialPen

    text.withUTF8Buffer { utf8 in
      for byte in utf8 {
        guard canContinue else { break }
        // Current embedded fonts contain ASCII glyphs only but it will return nil for any non-ASCII byte, so we can skip those.
        guard let scalar = Unicode.Scalar(UInt32(byte)),
          let glyph = F.glyph(for: scalar)
        else { continue }

        pen = drawGlyph(glyph, atPen: pen, color: color, clippedTo: clipFrame)
      }
    }

    return pen
  }
}

extension DrawingContext {
  @discardableResult
  mutating func drawASCII<F: Font>(
    _ bytes: borrowing Span<UInt8>,
    font: F.Type,
    atPen initialPen: PixelPoint,
    color: PixelColor32,
    clippedTo clipFrame: PixelRect? = nil
  ) -> PixelPoint {
    var pen = initialPen

    for byte in bytes {
      guard canContinue else { break }
      guard let scalar = Unicode.Scalar(UInt32(byte)),
        let glyph = F.glyph(for: scalar)
      else { continue }

      pen = drawGlyph(glyph, atPen: pen, color: color, clippedTo: clipFrame)
    }

    return pen
  }
}
