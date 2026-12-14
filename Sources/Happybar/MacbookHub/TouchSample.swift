/// One finger contact in normalized trackpad coordinates.
/// `x`: 0 = left edge, 1 = right edge. `y`: 0 = bottom edge, 1 = top edge.
/// `size` is the contact major-axis length (mm, from MTTouch.majorAxis).
/// `timestamp` is in seconds (arbitrary epoch, monotonic within a session).
public struct TouchSample: Equatable, Sendable {
    public var id: Int32
    public var x: Float
    public var y: Float
    public var size: Float
    public var timestamp: Double

    public init(id: Int32, x: Float, y: Float, size: Float, timestamp: Double) {
        self.id = id
        self.x = x
        self.y = y
        self.size = size
        self.timestamp = timestamp
    }
}
