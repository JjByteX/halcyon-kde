/*
    Halcyon switch for qqc2-desktop-style (replaces org.kde.desktop/private/SwitchIndicator.qml).

    Flat pill track, white pill knob inset evenly on all four sides. Off = grey track, on = accent-coloured track (blue by
    default) with a slightly darker 1px edge. Same design and colours as the Plasma theme switch.svg (tools/gen_switch.py).
    Symmetric by construction: the knob travels between `ring` and width - ring - knobWidth.

    Motion follows Apple's guidance (WWDC23 "Animate with springs"): no durations or easing curves, the knob and its press-stretch
    are damped springs. A spring keeps position AND velocity continuous, so toggling again mid-motion, or letting go of a drag,
    carries on from where the knob is at the speed it had instead of jumping. Slightly under-damped, so it settles with a hint of
    give, and lets the knob rebound slightly when it is released. With reduced animations (shortDuration 0) it jumps straight to the target.

    SPDX-License-Identifier: LGPL-3.0-only OR GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

Item {
    id: indicator

    property T.AbstractButton control
    property alias handle: handle

    implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.25)
    implicitWidth: Math.round(implicitHeight * 2.2)
    opacity: control && !control.enabled ? 0.6 : 1
    layer.enabled: opacity < 1.0

    Kirigami.Theme.colorSet: Kirigami.Theme.Button
    Kirigami.Theme.inherit: false

    readonly property bool dark: Kirigami.Theme.backgroundColor.hslLightness < 0.5
    // Even gap between track and knob (about 1/16 of the height, never thinner than 1px).
    readonly property int ring: Math.max(1, Math.round(height / 16))
    readonly property real knobWidth: Math.round((width - 2 * ring) * 0.575)
    // how far the knob widens while held (px), scaled by the press spring `press` (0..1)
    readonly property real stretch: Math.round(height * 0.3) * press

    // ---- springs: state is [value, velocity]; units are 0..1 (position) and 0..1 (press)
    readonly property real posTarget: control ? control.visualPosition : 0
    readonly property real pressTarget: control && control.down ? 1 : 0
    property real pos: 0
    property real posVel: 0
    property real press: 0
    property real pressVel: 0
    // omega (rad/s) and zeta (damping ratio). Values come from SwiftUI's spring(duration, bounce): omega = 2*pi/duration,
    // zeta = 1 - bounce. They follow open-source recreations of the iOS 26 / macOS Tahoe switch (Flutter glass_forge:
    // press = "snappy" 250ms bounce 0.25, release = bouncy 280ms bounce 0.45):
    //   SNAP    knob travel, 250ms / bounce 0.25     PRESS_IN  knob widens, same spring
    //   RELEASE knob narrows again, 280ms / bounce 0.45 (a visible squish and rebound)
    //   FOLLOW  finger on the knob: stiff, critically damped, no lag
    readonly property real snapW: 25.1
    readonly property real snapZ: 0.75
    readonly property real followW: 45
    readonly property real followZ: 1.0
    readonly property real pressW: pressTarget > 0 ? 25.1 : 22.4
    readonly property real pressZ: pressTarget > 0 ? 0.75 : 0.55
    readonly property bool animated: Kirigami.Units.shortDuration > 0

    Component.onCompleted: { pos = posTarget; press = pressTarget }
    onPosTargetChanged: if (!animated) { pos = posTarget; posVel = 0 }
    onPressTargetChanged: if (!animated) { press = pressTarget; pressVel = 0 }

    // semi-implicit Euler in 2ms substeps: stable and accurate at any frame rate, no overshoot from big frames
    function spring(x, v, target, w, z, dt) {
        const n = Math.max(1, Math.ceil(dt / 0.002))
        const h = dt / n
        for (let i = 0; i < n; ++i) {
            v += (-w * w * (x - target) - 2 * z * w * v) * h
            x += v * h
        }
        return [x, v]
    }

    FrameAnimation {
        running: indicator.visible && indicator.animated
            && (Math.abs(indicator.pos - indicator.posTarget) > 0.0005 || Math.abs(indicator.posVel) > 0.005
                || Math.abs(indicator.press - indicator.pressTarget) > 0.0005 || Math.abs(indicator.pressVel) > 0.005)
        onTriggered: {
            const dt = Math.min(frameTime, 0.05)
            const dragging = indicator.control && indicator.control.pressed   // finger on it: follow tightly
            const p = indicator.spring(indicator.pos, indicator.posVel, indicator.posTarget,
                dragging ? indicator.followW : indicator.snapW, dragging ? indicator.followZ : indicator.snapZ, dt)
            indicator.pos = p[0]; indicator.posVel = p[1]
            const q = indicator.spring(indicator.press, indicator.pressVel, indicator.pressTarget, indicator.pressW, indicator.pressZ, dt)
            indicator.press = q[0]; indicator.pressVel = q[1]
            // settled: land exactly on the target so nothing keeps repainting
            if (Math.abs(indicator.pos - indicator.posTarget) < 0.0005 && Math.abs(indicator.posVel) < 0.005) { indicator.pos = indicator.posTarget; indicator.posVel = 0 }
            if (Math.abs(indicator.press - indicator.pressTarget) < 0.0005 && Math.abs(indicator.pressVel) < 0.005) { indicator.press = indicator.pressTarget; indicator.pressVel = 0 }
        }
    }

    readonly property color onFill: Kirigami.Theme.highlightColor
    readonly property color onEdge: Qt.darker(onFill, 1.2)
    readonly property real travelStart: ring
    readonly property real travelEnd: width - ring - knobWidth - stretch

    // Off track
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.alpha(Kirigami.Theme.textColor, indicator.dark ? 0.15 : 0.10)
        border.width: 1
        border.color: indicator.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.045)
    }

    // On track: fades in with the knob's travel, so there is no geometry to get out of step and nothing to be lopsided
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: indicator.onFill
        border.width: 1
        border.color: indicator.onEdge
        opacity: Math.max(0, Math.min(1, indicator.pos))
    }

    Rectangle {
        id: handle

        // the spring may give a little past the ends; keep the knob inside the track
        x: Math.max(0, Math.min(indicator.width - width,
               indicator.travelStart + indicator.pos * (indicator.travelEnd - indicator.travelStart)))
        y: indicator.ring
        width: indicator.knobWidth + indicator.stretch
        height: indicator.height - 2 * indicator.ring
        radius: height / 2
        color: indicator.control && indicator.control.down ? (indicator.dark ? "#e4e4e6" : "#f1f1f2") : "#ffffff"

        Behavior on color {
            enabled: Kirigami.Units.shortDuration > 0
            ColorAnimation {
                duration: Kirigami.Units.shortDuration
            }
        }
    }

    // Keyboard focus: thin accent ring hugging the knob
    Rectangle {
        anchors.fill: handle
        anchors.margins: -indicator.ring
        radius: height / 2
        color: "transparent"
        border.width: indicator.ring
        border.color: Qt.alpha(Kirigami.Theme.highlightColor, 0.75)
        visible: indicator.control && indicator.control.visualFocus
    }
}
