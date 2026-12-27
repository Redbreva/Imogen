/// The two layers of this game's artwork, by the names the shared exporter uses.
extension Atlas {
    var pixels: [UInt8] { albedoPixels }
    var normals: [UInt8]? { normalPixels }
}
