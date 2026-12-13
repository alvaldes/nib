/// USB identity and protocol constants for the LetSketch tablet.
public enum TabletID {
    public static let vendorID = 0x6161
    public static let productID = 0x4D15
    /// Vendor-defined HID usage page that carries the full-mode reports.
    public static let vendorUsagePage = 0xFF00
    /// Requesting these string descriptor indices switches the firmware to full mode.
    public static let initializationStringIndices = [250, 200]
    public static let reportLength = 12
}
