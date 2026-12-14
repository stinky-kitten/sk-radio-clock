//
//  SpanRasterTarget.swift
//  sk-radio-clock
//
//  Created by Gary J.H. Atkinson on 2026-10-21.
//  Copyright © 2026 Stinky Kitten Ltd. All rights reserved.
//

enum DrawingOperation: Sendable {
  case fill
  case stroke
}

/// Applies the selected colour and coverage to spans preclipped by the caller.
/// Callers must succeed at `checkDeadline()` before painting a drawing unit.
/// All spans of an accepted unit may be painted without further authorisation.
/// Painters do not sample the deadline or inspect cancellation.
protocol SpanRasterTarget {
  var contextSize: PixelSize { get }

  /// Borrows initialised bytes for a coverage row of at least `contextSize.width`.
  /// Storage is separate from the destination and exclusive to the active
  /// rasteriser. Use the view only within the current drawing operation.
  var coverageScratch: UnsafeMutableBufferPointer<UInt8> { get }

  /// Returns whether the next drawing unit is authorised to paint.
  mutating func checkDeadline() -> Bool

  /// Paints consecutive pixels using one borrowed coverage value per pixel.
  /// Requires `0 <= y < contextSize.height`,
  /// `0 <= from <= contextSize.width` and `coverage.count <= contextSize.width - from`.
  mutating func paintSpan(
    y: Int,
    from x: Int,
    coverage: Span<UInt8>,
    operation: DrawingOperation
  )

  /// Paints a half-open span with constant coverage. Requires
  /// `0 <= y < contextSize.height` and `0 <= from <= to <= contextSize.width`.
  mutating func paintSpan(
    y: Int,
    from x: Int,
    to endX: Int,
    coverage: UInt8,
    operation: DrawingOperation
  )
}

extension SpanRasterTarget {

  /// Fills a convex quadrilateral, with vertices in boundary order.
  /// Shared edges follow a half-open rule. Geometry must be finite.
  mutating func fillQuad(_ quad: DrawingQuad) -> Bool {
    var minY = quad.vertices[0].y
    var maxY = quad.vertices[0].y
    for vertex in quad.vertices {
      minY = min(minY, vertex.y)
      maxY = max(maxY, vertex.y)
    }

    let firstRow = clippedPixelBound(minY.rounded(.up), limit: contextSize.height)
    let endRow = clippedPixelBound(maxY.rounded(.up), limit: contextSize.height)

    for y in firstRow..<endRow {
      let sampleY = Float(y)
      var minX = Float.infinity
      var maxX = -Float.infinity

      for edgeIndex in 0..<4 {
        let a = quad.vertices[edgeIndex]
        let b = quad.vertices[(edgeIndex + 1) % 4]

        guard sampleY >= min(a.y, b.y), sampleY < max(a.y, b.y) else { continue }
        let intersectionX =
          a.x + (sampleY - a.y) * (b.x - a.x) / (b.y - a.y)
        minX = min(minX, intersectionX)
        maxX = max(maxX, intersectionX)
      }
      guard minX < maxX else { continue }

      let firstColumn = clippedPixelBound(minX.rounded(.up), limit: contextSize.width)
      let endColumn = clippedPixelBound(maxX.rounded(.up), limit: contextSize.width)

      guard checkDeadline() else { return false }
      paintSpan(y: y, from: firstColumn, to: endColumn, coverage: 255, operation: .fill)
    }
    return true
  }

  /// Fills a fractional circle without rounding its centre or radius.
  @discardableResult
  mutating func fillCircle(centre: DrawingPoint, radius: Float) -> Bool {
    guard radius > 0 else { return true }

    let firstRow = clippedPixelBound((centre.y - radius).rounded(.up), limit: contextSize.height)
    let endRow = clippedEnd(after: centre.y + radius, limit: contextSize.height)

    // The guard can be removed after input validation, but it is a useful sanity check for now.
    guard firstRow < endRow else { return true }
    for y in firstRow..<endRow {
      let deltaY = Float(y) - centre.y
      let halfChordWidth = max(0, radius * radius - deltaY * deltaY).squareRoot()
      let minX = centre.x - halfChordWidth
      let maxX = centre.x + halfChordWidth

      let firstColumn = clippedPixelBound(minX.rounded(.up), limit: contextSize.width)
      let endColumn = clippedEnd(after: maxX, limit: contextSize.width)
      guard checkDeadline() else { return false }
      paintSpan(y: y, from: firstColumn, to: endColumn, coverage: 255, operation: .fill)
    }
    return true
  }
}

private let minimumTangentCircleRadius: Float = 24

extension SpanRasterTarget {
  /// Fills a disk in destination drawing coordinates. Pixel `(x, y)` occupies
  /// `[x, x + 1) × [y, y + 1)`. Convert a pixel address with `drawingCentre`
  /// when centring the disk on that pixel.
  /// Uses a tangent for boundary cells at radii of 24 pixels or greater,
  /// with refined-chord coverage for smaller disks and ambiguous arcs.
  #if SK_RADIO_CLOCK_CIRCLE_IN_SRAM
    // The Pico SDK copies .time_critical into SRAM at startup.
    @section(".time_critical.drawing.circle")
  #endif
  mutating func fillAntialiasedCircle(centre: DrawingPoint, radius: Float) -> Bool {
    guard centre.x.isFinite, centre.y.isFinite, radius.isFinite, radius > 0 else { return true }
    let x = centre.x
    let y = centre.y
    let r = radius
    let width = contextSize.width
    let height = contextSize.height

    func halfChord(at distance: Float) -> Float {
      max(0, (r - distance) * (r + distance)).squareRoot()
    }

    let firstRow = clippedPixelBound((y - r).rounded(.down), limit: height)
    let endRow = clippedPixelBound((y + r).rounded(.up), limit: height)
    guard firstRow < endRow, x + r > 0, clippedPixelBound((x - r).rounded(.down), limit: width) < width else {
      return true
    }
    var coverageRow = MutableSpan(_unsafeElements: coverageScratch)

    let useTangent = radius >= minimumTangentCircleRadius
    for row in firstRow..<endRow {
      let top = Float(row) - y
      let bottom = top + 1
      let outerHalfChord = halfChord(at: max(top, -bottom, 0))
      guard outerHalfChord > 0 else { continue }
      let start = clippedPixelBound((x - outerHalfChord).rounded(.down), limit: width)
      let end = clippedPixelBound((x + outerHalfChord).rounded(.up), limit: width)
      guard start < end else { continue }

      // The narrower chord at the far edge of the row bounds every cell
      // whose four corners are in the disk.
      let innerHalfChord = halfChord(at: max(abs(top), abs(bottom)))
      let fullStart = clippedPixelBound((x - innerHalfChord).rounded(.up), limit: width)
      let fullEnd = clippedPixelBound((x + innerHalfChord).rounded(.down), limit: width)
      if start >= fullStart, end <= fullEnd {
        guard checkDeadline() else { return false }
        paintSpan(y: row, from: start, to: end, coverage: 255, operation: .fill)
        continue
      }

      let interiorStart = max(start, fullStart)
      let interiorEnd = min(end, fullEnd)
      let hasInterior = interiorStart < interiorEnd
      // Without an interior, the first range covers the entire candidate row.
      let leftEnd = hasInterior ? interiorStart : end
      let rightStart = hasInterior ? interiorEnd : end
      let boundaries: InlineArray<2, Range<Int>> = [start..<leftEnd, rightStart..<end]
      for columns in boundaries {
        for column in columns {
          let pixel = PixelPoint(x: column, y: row)
          let tangent = useTangent ? tangentCircleCoverage(at: pixel, centre: centre, radius: radius) : nil
          coverageRow[column - start] =
            (tangent ?? diskCoverage(at: pixel, centre: centre, radius: radius))
            .unitQuantized8
        }
      }

      guard checkDeadline() else { return false }
      if start < leftEnd {
        paintSpan(y: row, from: start, coverage: coverageRow.span.extracting(first: leftEnd - start), operation: .fill)
      }
      if hasInterior {
        paintSpan(y: row, from: interiorStart, to: interiorEnd, coverage: 255, operation: .fill)
      }
      if rightStart < end {
        let rightCoverage = coverageRow.span.extracting((rightStart - start)..<(end - start))
        paintSpan(y: row, from: rightStart, coverage: rightCoverage, operation: .fill)
      }
    }
    return true
  }
}

func clippedPixelBound(_ rounded: Float, limit: Int) -> Int {
  guard rounded > 0 else { return 0 }
  // Keep the destination limit exact and saturate coordinates outside Int's range.
  return min(Int(exactly: rounded) ?? limit, limit)
}

private func clippedEnd(after coordinate: Float, limit: Int) -> Int {
  guard coordinate >= 0 else { return 0 }
  let last = clippedPixelBound(coordinate.rounded(.down), limit: limit)
  return last < limit ? last + 1 : limit
}
