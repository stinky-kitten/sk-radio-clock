//
//  AnalogueClockFace.swift
//  sk-radio-clock
//
//  Created by Gary J.H. Atkinson on 2026-10-20.
//  Copyright © 2026 Stinky Kitten Ltd. All rights reserved.
//

struct AnalogueClockFace: ClockFace {

  private let configuration: ClockConfiguration
  let layoutMetrics: LayoutMetrics
  let theme: Theme

  init(size: PixelSize, configuration: ClockConfiguration) {
    self.layoutMetrics = LayoutMetrics(size: size)
    self.configuration = configuration
    switch configuration.theme {
    case .standard:
      self.theme = .standard
    }
  }

  private static func drawBackground(
    into context: inout DrawingContext, layout: LayoutMetrics, theme: Theme
  ) -> Bool {
    context.fillColor = theme.backgroundColor
    guard context.fillRect(context.contextFrame) else { return false }
    let centre = layout.centre
    context.fillColor = theme.bezelColor
    guard context.fillAntialiasedCircle(centre: centre, radius: layout.dialRadius)
    else { return false }

    context.fillColor = theme.faceColor
    guard context.fillAntialiasedCircle(centre: centre, radius: layout.faceRadius)
    else { return false }

    context.fillColor = theme.markerColor
    for marker in 0..<12 {
      let major = marker % 3 == 0
      let geometry = layout.radialRectangle(
        angle: Float(marker) * (.tau / 12),
        innerRadius: major ? layout.majorMarkerInnerRadius : layout.minorMarkerInnerRadius,
        outerRadius: layout.markerOuterRadius,
        width: major ? layout.majorMarkerWidth : layout.minorMarkerWidth
      )
      guard context.fillAntialiasedQuad(geometry) else { return false }
    }
    return true
  }

  func render(
    into drawingContext: inout DrawingContext,
    displaySnapshot: MSFDisplaySnapshot
  ) -> Bool {
    guard drawingContext.contextSize == layoutMetrics.panelSize else { return false }

    guard Self.drawBackground(into: &drawingContext, layout: layoutMetrics, theme: theme) else { return false }

    let angles = HandAngles(snapshot: displaySnapshot.clockSnapshot)
    if let hour = angles.hour {
      drawingContext.fillColor = theme.hourHandColor
      let geometry = layoutMetrics.radialRectangle(angle: hour, dimensions: layoutMetrics.hourHand)
      let completed = drawingContext.fillAntialiasedQuad(geometry)
      guard completed else { return false }
    }

    if let minute = angles.minute {
      drawingContext.fillColor = theme.minuteHandColor
      let geometry = layoutMetrics.radialRectangle(angle: minute, dimensions: layoutMetrics.minuteHand)
      let completed = drawingContext.fillAntialiasedQuad(geometry)
      guard completed else { return false }
    }

    if let second = angles.second {
      drawingContext.fillColor = theme.secondHandColor
      let geometry = layoutMetrics.radialRectangle(angle: second, dimensions: layoutMetrics.secondHand)
      let completed = drawingContext.fillAntialiasedQuad(geometry)
      guard completed else { return false }
    }

    if angles.hour != nil || angles.minute != nil || angles.second != nil {
      drawingContext.fillColor = theme.centreBossColor
      let completed = drawingContext.fillAntialiasedCircle(
        centre: layoutMetrics.centre, radius: layoutMetrics.centreBossRadius)
      guard completed else { return false }
    }

    if configuration.timeSource == .msf {
      drawingContext.fillColor = displaySnapshot.signalHigh ? theme.indicatorHighColor : theme.indicatorLowColor
      return drawingContext.fillRect(layoutMetrics.indicatorFrame)
    }
    return true
  }

}

extension AnalogueClockFace {
  struct HandAngles {
    let hour: Float?
    let minute: Float?
    let second: Float?

    init(snapshot: ClockSnapshot) {
      let time = snapshot.calendarDateTime

      let seconds: Float? =
        snapshot.hasSecondTiming
        ? time.second.map { Float($0) + Float(snapshot.subsecondMicroseconds) / 1_000_000 } : nil

      let minutes: Float? =
        snapshot.hasMinute
        ? time.minute.map { Float($0) + (seconds ?? 0) / 60 } : nil

      second = seconds.map { $0 * (.tau / 60) }
      minute = minutes.map { $0 * (.tau / 60) }

      hour =
        snapshot.hasHour
        ? time.hour.map { (Float($0 % 12) + (minutes ?? 0) / 60) * (.tau / 12) } : nil
    }
  }
}
