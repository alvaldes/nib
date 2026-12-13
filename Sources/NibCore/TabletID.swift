/// USB identity and protocol constants for the LetSketch tablet.
public enum TabletID {
    public static let vendorID = 0x6161
    public static let productID = 0x4D15
    /// Vendor-defined HID usage page that carries the full-mode reports.
    public static let vendorUsagePage = 0xFF00
    /// Requesting these string descriptor indices switches the firmware to full mode.
    public static let initializationStringIndices = [250, 200]
    public static let reportLength = 12
    /// Full-mode digitizer range (OpenTabletDriver LetSketch WP9620C config, 254 × 158.75 mm).
    public static let maxX = 50800
    public static let maxY = 31750
    /// Observed maximum pressure in full mode (0x2000).
    public static let maxPressure = 8192
    /// Digitizer resolution: 50800 units over 254 mm.
    public static let unitsPerMillimeter = 200
}
