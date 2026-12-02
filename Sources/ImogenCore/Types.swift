import Foundation

public struct Vec2: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    public static func + (lhs: Vec2, rhs: Vec2) -> Vec2 { Vec2(lhs.x + rhs.x, lhs.y + rhs.y) }
    public static func - (lhs: Vec2, rhs: Vec2) -> Vec2 { Vec2(lhs.x - rhs.x, lhs.y - rhs.y) }
    public static func * (lhs: Vec2, rhs: Double) -> Vec2 { Vec2(lhs.x * rhs, lhs.y * rhs) }
}

public struct Rect: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var maxX: Double { x + width }
    public var minY: Double { y }
    public var maxY: Double { y + height }
    public var midX: Double { x + width * 0.5 }
    public var midY: Double { y + height * 0.5 }

    public func intersects(_ other: Rect) -> Bool {
        minX < other.maxX && maxX > other.minX && minY < other.maxY && maxY > other.minY
    }

    public func contains(_ p: Vec2) -> Bool {
        p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }
}

public enum ImogenConfig {
    /// Playfield coordinate space matches 2x BBC Micro Mode 4 (320x256 -> 640x512).
    public static let worldWidth: Double = 640.0
    public static let worldHeight: Double = 512.0
    public static let initialChanges: Int = 150
    public static let gravity: Double = 940.0
}

public enum ImogenForm: String, CaseIterable, Codable, Sendable {
    case wizard
    case cat
    case monkey
    case duck

    public var displayName: String {
        switch self {
        case .wizard: return "WIZARD"
        case .cat: return "CAT"
        case .monkey: return "MONKEY"
        case .duck: return "DUCK"
        }
    }

    /// Bounding hitbox width & height in 640x512 world units.
    public var hitSize: Vec2 {
        switch self {
        case .wizard: return Vec2(26, 56)
        case .cat: return Vec2(32, 26)
        case .monkey: return Vec2(26, 42)
        case .duck: return Vec2(32, 30)
        }
    }

    public var moveSpeed: Double {
        switch self {
        case .wizard: return 132.0
        case .cat: return 142.0
        case .monkey: return 156.0
        case .duck: return 172.0
        }
    }

    public var airMoveSpeed: Double {
        switch self {
        case .cat: return 196.0
        default: return moveSpeed
        }
    }

    public var jumpSpeed: Double {
        switch self {
        case .wizard: return 295.0
        case .cat: return 435.0
        case .monkey: return 325.0
        case .duck: return 260.0
        }
    }

    public var canCarryItems: Bool { self == .wizard }
    public var canClimbRopes: Bool { self == .monkey }
    public var canFly: Bool { self == .duck }
}

/// Pure cardinal Morph Wheel selector & zero-waste release resolver used by controller input and unit tests.
public enum MorphWheelHelper {
    public static func directionSelection(x: Float, y: Float, deadzone: Float = 0.36) -> ImogenForm? {
        let mag = hypotf(x, y)
        guard mag >= deadzone else { return nil }
        if abs(y) >= abs(x) {
            return y > 0 ? .wizard : .duck
        } else {
            return x < 0 ? .cat : .monkey
        }
    }

    public static func commitOnRelease(
        selection: ImogenForm?,
        currentForm: ImogenForm,
        availableForms: [ImogenForm]
    ) -> ImogenForm? {
        guard let target = selection else { return nil }
        guard target != currentForm, availableForms.contains(target) else { return nil }
        return target
    }
}

public enum Facing: Int, Codable, Sendable {
    case left = -1
    case right = 1
}

public enum RoomTheme: Int, Codable, CaseIterable, Sendable {
    case cathedralVault = 0
    case floodedCistern = 1
    case bellTower = 2
    case alchemistCellar = 3
    case clockworkSpire = 4

    public var subtitle: String {
        switch self {
        case .cathedralVault: return "CATHEDRAL VAULT"
        case .floodedCistern: return "FLOODED CISTERN"
        case .bellTower: return "BELL TOWER"
        case .alchemistCellar: return "ALCHEMIST CELLAR"
        case .clockworkSpire: return "CLOCKWORK SPIRE"
        }
    }
}

public enum PlatformStyle: Int, Codable, Sendable {
    case stone = 0
    case timber = 1
    case brick = 2
    case trapdoor = 3
    case doorWood = 4
    case doorIron = 5
    case breakable = 6
    case timedGate = 7
}

public struct PlatformTile: Equatable, Codable, Sendable {
    public var id: String
    public var rect: Rect
    public var style: PlatformStyle
    public var solid: Bool
    /// Used in Time Flies / timed gates for open phase.
    public var cyclePeriod: Double
    public var cycleOffset: Double

    public init(id: String, rect: Rect, style: PlatformStyle = .stone, solid: Bool = true,
                cyclePeriod: Double = 0, cycleOffset: Double = 0) {
        self.id = id
        self.rect = rect
        self.style = style
        self.solid = solid
        self.cyclePeriod = cyclePeriod
        self.cycleOffset = cycleOffset
    }
}

public struct RopeDef: Equatable, Codable, Sendable {
    public var id: String
    public var x: Double
    public var topY: Double
    public var bottomY: Double
    public var visible: Bool
    /// True for horizontal sliding pulley / trolley ropes (e.g. Applesource, Gnu Problem).
    public var slideMinX: Double
    public var slideMaxX: Double

    public init(id: String, x: Double, topY: Double, bottomY: Double, visible: Bool = true,
                slideMinX: Double = 0, slideMaxX: Double = 0) {
        self.id = id
        self.x = x
        self.topY = topY
        self.bottomY = bottomY
        self.visible = visible
        self.slideMinX = slideMinX
        self.slideMaxX = slideMaxX
    }
}

public struct LightAnchor: Equatable, Codable, Sendable {
    public var pos: Vec2
    public var radius: Double
    public var r: Float
    public var g: Float
    public var b: Float
    public var intensity: Float
    public var flickers: Bool

    public init(pos: Vec2, radius: Double = 180, r: Float = 1.0, g: Float = 0.68, b: Float = 0.30,
                intensity: Float = 1.0, flickers: Bool = true) {
        self.pos = pos
        self.radius = radius
        self.r = r
        self.g = g
        self.b = b
        self.intensity = intensity
        self.flickers = flickers
    }
}

public enum ItemKind: String, CaseIterable, Codable, Sendable {
    case bowAndArrow
    case bottleEmpty
    case bottleWater
    case bottlePoison
    case whip
    case frog
    case saxophone
    case taperUnlit
    case taperLit
    case bowlEmpty
    case bowlPowder
    case revolver
    case axe
    case bellHammer
    case metalRing
    case apple
    case tulipBulb
    case banana
    case cannonball
    case firework
    case pocketWatch

    public var label: String {
        switch self {
        case .bowAndArrow: return "BOW & ARROWS"
        case .bottleEmpty: return "GLASS FLASK"
        case .bottleWater: return "WATER FLASK"
        case .bottlePoison: return "POISON FLASK"
        case .whip: return "LEATHER WHIP"
        case .frog: return "TOAD"
        case .saxophone: return "BRASS HORN"
        case .taperUnlit: return "WAX TAPER"
        case .taperLit: return "LIT TAPER"
        case .bowlEmpty: return "IRON BOWL"
        case .bowlPowder: return "POWDER BOWL"
        case .revolver: return "FLINT PISTOL"
        case .axe: return "IRON AXE"
        case .bellHammer: return "BELL MALLET"
        case .metalRing: return "IRON RING"
        case .apple: return "APPLE"
        case .tulipBulb: return "TULIP BULB"
        case .banana: return "BANANA"
        case .cannonball: return "CANNONBALL"
        case .firework: return "FIREWORK"
        case .pocketWatch: return "CHRONOMETER"
        }
    }
}

public enum PropKind: String, Codable, Sendable {
    case balloonChair
    case babyObstacle
    case waterBucket
    case poisonDrip
    case vinePlant
    case dogWhippet
    case dogBowl
    case signSpeak
    case signGnu
    case tntBarrel
    case powderPile
    case brazier
    case bellMounted
    case magnetBlock
    case hookSlot
    case appleTree
    case hamsterRunner
    case hangingWeight
    case tulipPlot
    case baboonKeeper
    case seesawCatapult
    case eggRelic
    case fuseSocket
    case clockMechanism
}

public struct ItemInstance: Equatable, Codable, Sendable {
    public var id: String
    public var kind: ItemKind
    public var pos: Vec2
    public var collected: Bool
    public var visible: Bool

    public init(id: String, kind: ItemKind, pos: Vec2, collected: Bool = false, visible: Bool = true) {
        self.id = id
        self.kind = kind
        self.pos = pos
        self.collected = collected
        self.visible = visible
    }
}

public struct PropInstance: Equatable, Codable, Sendable {
    public var id: String
    public var kind: PropKind
    public var pos: Vec2
    public var size: Vec2
    public var state: Int
    public var timer: Double
    public var facing: Facing
    public var linkedId: String

    public init(id: String, kind: PropKind, pos: Vec2, size: Vec2 = Vec2(36, 44),
                state: Int = 0, timer: Double = 0, facing: Facing = .left, linkedId: String = "") {
        self.id = id
        self.kind = kind
        self.pos = pos
        self.size = size
        self.state = state
        self.timer = timer
        self.facing = facing
        self.linkedId = linkedId
    }

    public var rect: Rect {
        Rect(x: pos.x - size.x * 0.5, y: pos.y - size.y, width: size.x, height: size.y)
    }
}

public struct Projectile: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case arrow, bullet, ring, firework, cannonball
    }
    public var kind: Kind
    public var pos: Vec2
    public var vel: Vec2
    public var age: Double = 0
    public var alive: Bool = true
}

public struct LevelDef: Sendable {
    public var number: Int
    public var codeName: String
    public var title: String
    public var theme: RoomTheme
    public var hint: String
    public var spawnPos: Vec2
    public var spellPos: Vec2
    public var teleportPos: Vec2
    public var allowedForms: [ImogenForm]
    public var platforms: [PlatformTile]
    public var ropes: [RopeDef]
    public var items: [ItemInstance]
    public var props: [PropInstance]
    public var torches: [LightAnchor]
    public var skylightX: [Double]

    public init(number: Int, codeName: String, title: String, theme: RoomTheme, hint: String,
                spawnPos: Vec2, spellPos: Vec2, teleportPos: Vec2, allowedForms: [ImogenForm],
                platforms: [PlatformTile], ropes: [RopeDef], items: [ItemInstance],
                props: [PropInstance], torches: [LightAnchor], skylightX: [Double] = [190, 450]) {
        self.number = number
        self.codeName = codeName
        self.title = title
        self.theme = theme
        self.hint = hint
        self.spawnPos = spawnPos
        self.spellPos = spellPos
        self.teleportPos = teleportPos
        self.allowedForms = allowedForms
        self.platforms = platforms
        self.ropes = ropes
        self.items = items
        self.props = props
        self.torches = torches
        self.skylightX = skylightX
    }
}

public struct PlayerState: Equatable, Sendable {
    public var pos: Vec2
    public var vel: Vec2 = .zero
    public var facing: Facing = .right
    public var form: ImogenForm = .wizard
    public var carrying: ItemKind? = nil
    public var onGround: Bool = false
    public var onRopeId: String? = nil
    public var walkCycle: Double = 0
    public var climbCycle: Double = 0
    public var castTimer: Double = 0
    public var flapTimer: Double = 0
    public var alive: Bool = true

    public var rect: Rect {
        let s = form.hitSize
        return Rect(x: pos.x - s.x * 0.5, y: pos.y - s.y, width: s.x, height: s.y)
    }
}

public enum GamePhase: Equatable, Sendable {
    case title
    case levelIntro(timer: Double)
    case playing
    case levelComplete(timer: Double)
    case gameOver(timer: Double)
    case victory
}

public struct InputState: Sendable {
    public var left: Bool = false
    public var right: Bool = false
    public var up: Bool = false
    public var down: Bool = false
    public var jumpPressed: Bool = false
    public var jumpHeld: Bool = false
    public var usePressed: Bool = false
    public var dropPressed: Bool = false
    public var morphTo: ImogenForm? = nil
    public var cycleForm: Bool = false
    public var restartPressed: Bool = false

    public init(left: Bool = false, right: Bool = false, up: Bool = false, down: Bool = false,
                jumpPressed: Bool = false, jumpHeld: Bool = false, usePressed: Bool = false,
                dropPressed: Bool = false, morphTo: ImogenForm? = nil, cycleForm: Bool = false,
                restartPressed: Bool = false) {
        self.left = left
        self.right = right
        self.up = up
        self.down = down
        self.jumpPressed = jumpPressed
        self.jumpHeld = jumpHeld
        self.usePressed = usePressed
        self.dropPressed = dropPressed
        self.morphTo = morphTo
        self.cycleForm = cycleForm
        self.restartPressed = restartPressed
    }
}

public enum GameEvent: Sendable {
    case footstep(ImogenForm)
    case jump(ImogenForm)
    case morph(ImogenForm, pos: Vec2)
    case pickup(ItemKind)
    case drop(ItemKind)
    case shootArrow(Vec2)
    case shootPistol(Vec2)
    case balloonPop(Vec2)
    case whipCrack(Vec2)
    case dogBark(Vec2)
    case pourWater(Vec2)
    case bellToll(Vec2)
    case saxPlay(Vec2)
    case magnetClank(Vec2)
    case axeChop(Vec2)
    case explosion(Vec2)
    case frogCroak(Vec2)
    case gateOpen(Vec2)
    case growth(Vec2)
    case fireworkLaunch(Vec2)
    case spellCollect(Vec2)
    case teleportComplete(Vec2)
    case death(Vec2)
    case emptyFail
}

public struct LevelBestRecord: Codable, Equatable, Sendable {
    public var levelNumber: Int
    public var fewestChangesUsed: Int
    public var bestTimeSeconds: Double

    public init(levelNumber: Int, fewestChangesUsed: Int, bestTimeSeconds: Double) {
        self.levelNumber = levelNumber
        self.fewestChangesUsed = fewestChangesUsed
        self.bestTimeSeconds = bestTimeSeconds
    }
}

public struct QuestScoreEntry: Codable, Equatable, Sendable {
    public var initials: String
    public var levelsCleared: Int
    public var changesRemaining: Int
    public var totalTimeSeconds: Double

    public init(initials: String, levelsCleared: Int, changesRemaining: Int, totalTimeSeconds: Double) {
        self.initials = initials
        self.levelsCleared = levelsCleared
        self.changesRemaining = changesRemaining
        self.totalTimeSeconds = totalTimeSeconds
    }
}
