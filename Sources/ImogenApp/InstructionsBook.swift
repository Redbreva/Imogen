import Foundation

struct InstructionLine {
    enum Role {
        case heading      // BBC Cyan/Blue (Mode 7) or Gold in HD
        case subheading   // BBC Yellow (Mode 7) or Cyan in HD
        case body         // White narrative text
        case accent       // BBC Green (Mode 7) or Warm Gold key highlight
        case mono         // Fixed-width columns (controls / passwords)
        case spacer       // Half-line vertical gap
    }

    let role: Role
    let text: String
}

struct InstructionPage {
    let title: String
    let subtitle: String
    let lines: [InstructionLine]
}

/// Faithful 12-page digital manual transcribed from Michael St Aubyn's 1986 BBC BASIC instructions
/// (`reference/Imogen Instructions in BBC BASIC.txt`) plus a modern macOS / DualSense / Xbox quick reference.
enum InstructionsBook {
    static let passwordsPageIndex = 11

    static let pages: [InstructionPage] = [
        // Page 1: Title & Overview (BBC BASIC lines 90-200)
        InstructionPage(
            title: "IMOGEN — 1986 MANUAL",
            subtitle: "ORIGINAL BBC MICRO DISC INSTRUCTIONS",
            lines: [
                InstructionLine(role: .subheading, text: "'IMOGEN' is an animated adventure game on disc."),
                InstructionLine(role: .body, text: "There are sixteen sections, each loaded into memory"),
                InstructionLine(role: .body, text: "as required. Each section contains a number of"),
                InstructionLine(role: .body, text: "puzzles based on a particular theme."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "It is not possible to be killed off although the"),
                InstructionLine(role: .body, text: "number of times you can change character has been"),
                InstructionLine(role: .body, text: "limited (150 transformations across the quest)."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .heading, text: "Original 1986 BBC Controls:"),
                InstructionLine(role: .mono, text: "  Character:  Z = Left   X = Right   RETURN = Action"),
                InstructionLine(role: .mono, text: "  Icons    :  [ / ] = Pointer        SPACE  = Select"),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .accent, text: "Tip: Page 11 lists macOS, DualSense & Xbox controls."),
                InstructionLine(role: .accent, text: "     Press P to jump straight to Chamber Passwords."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .subheading, text: "Written by Michael St Aubyn · (C) Micro Power 1986")
            ]
        ),

        // Page 2: The Story — Part I (BBC BASIC lines 240-270)
        InstructionPage(
            title: "THE STORY — PART I",
            subtitle: "THE FALL OF EGMAIN",
            lines: [
                InstructionLine(role: .body, text: "When the townspeople of Egmain were besieged by a"),
                InstructionLine(role: .body, text: "monstrous fire-breathing dragon they called for the"),
                InstructionLine(role: .body, text: "assistance of Imogen, a local wizard with powers of"),
                InstructionLine(role: .body, text: "metamorphosis."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "Responding to their pleas, he transformed himself"),
                InstructionLine(role: .body, text: "into a dragon even more powerful than the real one."),
                InstructionLine(role: .body, text: "The monster was quickly destroyed, but the strain of"),
                InstructionLine(role: .body, text: "the transformation was so great that when Imogen"),
                InstructionLine(role: .body, text: "returned to his normal state, his mind snapped."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "He forgot his friendship to the townspeople and used"),
                InstructionLine(role: .body, text: "his power to destroy their crops, burn their houses"),
                InstructionLine(role: .body, text: "and fill the sky with black clouds so that the town"),
                InstructionLine(role: .body, text: "was in permanent night."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .subheading, text: "After a few weeks of this a spokesman set forth to"),
                InstructionLine(role: .subheading, text: "seek the advice of the greatest and wisest wizard.")
            ]
        ),

        // Page 3: The Story — Part II (BBC BASIC lines 300-330)
        InstructionPage(
            title: "THE STORY — PART II",
            subtitle: "THE MOUNTAIN CAVERN",
            lines: [
                InstructionLine(role: .body, text: "When the Great Wizard had heard the story he said:"),
                InstructionLine(role: .accent, text: "\"The insanity will pass, but until that time he"),
                InstructionLine(role: .accent, text: "must be imprisoned. I shall design a cave to hold"),
                InstructionLine(role: .accent, text: "him and your craftsmen will construct it in the"),
                InstructionLine(role: .accent, text: "mountain that overlooks the town.\""),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "\"How will we know when to release him?\" asked the"),
                InstructionLine(role: .body, text: "spokesman. \"He will free himself when the time is"),
                InstructionLine(role: .body, text: "right. I shall provide the spell for his release and"),
                InstructionLine(role: .body, text: "split it in twain four times."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "The sixteen pieces will then be placed within the"),
                InstructionLine(role: .body, text: "cavern and the route to each guarded by a test of"),
                InstructionLine(role: .body, text: "stamina and intelligence. Only when he is fully"),
                InstructionLine(role: .body, text: "recovered will he be able to retrieve the entire"),
                InstructionLine(role: .body, text: "spell and set himself free.\""),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .subheading, text: "So Imogen was secured, ready to begin his quest.")
            ]
        ),

        // Page 4: Game Objective (BBC BASIC lines 350-390)
        InstructionPage(
            title: "GAME OBJECTIVE",
            subtitle: "ASSEMBLING THE SIXTEEN FRAGMENTS",
            lines: [
                InstructionLine(role: .heading, text: "The Quest for Freedom"),
                InstructionLine(role: .body, text: "The objective is to assemble all sixteen spell"),
                InstructionLine(role: .body, text: "fragments by solving the puzzles in each section of"),
                InstructionLine(role: .body, text: "the game. The completed spell can then be activated"),
                InstructionLine(role: .body, text: "to escape from the cavern."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "As a wizard, you can hold and use objects discovered"),
                InstructionLine(role: .body, text: "in the caves, and also transform yourself into"),
                InstructionLine(role: .body, text: "different creatures - a monkey to climb ropes and"),
                InstructionLine(role: .body, text: "trees, and a cat to leap rocks and wide chasms."),
                InstructionLine(role: .body, text: "(Later chambers also unlock the winged Duck form.)"),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "There are two ways to enter a new section. One is"),
                InstructionLine(role: .body, text: "to find and use the spell fragment in the previous"),
                InstructionLine(role: .body, text: "section, the other is to use a password / Chamber"),
                InstructionLine(role: .body, text: "Select which will transport you to your destination.")
            ]
        ),

        // Page 5: Controlling the Characters — I (BBC BASIC lines 410-450)
        InstructionPage(
            title: "CONTROLLING CHARACTERS — I",
            subtitle: "WIZARD & MONKEY ABILITIES",
            lines: [
                InstructionLine(role: .heading, text: "Wizard:"),
                InstructionLine(role: .body, text: "Walk left and right using the motion keys. Press"),
                InstructionLine(role: .body, text: "RETURN while moving (or Space on macOS) to jump."),
                InstructionLine(role: .body, text: "(RETURN on its own has no effect unless holding an"),
                InstructionLine(role: .body, text: "object, when it uses that item.)"),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .heading, text: "Monkey:"),
                InstructionLine(role: .body, text: "Same as the wizard except you can jump on the spot"),
                InstructionLine(role: .body, text: "by just pressing RETURN/Jump. Also the monkey can"),
                InstructionLine(role: .body, text: "use the ropes - climb up with Up/Jump, slide down"),
                InstructionLine(role: .body, text: "with Down/release."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "To hold your position on a rope, stay still between"),
                InstructionLine(role: .body, text: "climbs, and to jump off press Left or Right for the"),
                InstructionLine(role: .body, text: "direction you are facing.")
            ]
        ),

        // Page 6: Controlling the Characters — II (BBC BASIC lines 470-500)
        InstructionPage(
            title: "CONTROLLING CHARACTERS — II",
            subtitle: "CAT LEAPING & LEDGE TECHNIQUE",
            lines: [
                InstructionLine(role: .heading, text: "Cat:"),
                InstructionLine(role: .body, text: "Same as the wizard except the height and range of"),
                InstructionLine(role: .body, text: "the leap are greater. The distance covered by the"),
                InstructionLine(role: .body, text: "cat while jumping is increased by holding down the"),
                InstructionLine(role: .body, text: "motion key during flight."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .subheading, text: "Classic Platform Tips from the 1986 Manual:"),
                InstructionLine(role: .body, text: "- You can walk almost halfway over the edge of a"),
                InstructionLine(role: .body, text: "  platform before starting to slip - useful when"),
                InstructionLine(role: .body, text: "  attempting wide gaps by delaying the leap."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "- When jumping onto a ledge keep the motion key"),
                InstructionLine(role: .body, text: "  pressed so you start walking on touch-down."),
                InstructionLine(role: .body, text: "- If you fail to reach a platform from a rope, try"),
                InstructionLine(role: .body, text: "  again from a higher point.")
            ]
        ),

        // Page 7: Using the Icons — I (BBC BASIC lines 520-560)
        InstructionPage(
            title: "USING THE ICONS — I",
            subtitle: "TOP-BAR SYSTEM & DISC SAVE ICONS",
            lines: [
                InstructionLine(role: .body, text: "All aspects of the original game other than character"),
                InstructionLine(role: .body, text: "motion are controlled via Icons at the top of the"),
                InstructionLine(role: .body, text: "screen. On BBC Micro, move the pointer over an Icon"),
                InstructionLine(role: .body, text: "and press SPACE BAR to activate it."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .heading, text: "Disc Icon (Original Save / Load):"),
                InstructionLine(role: .body, text: "Used for saving and loading game positions. Follow"),
                InstructionLine(role: .body, text: "the prompts at the top of the screen: enter up to"),
                InstructionLine(role: .body, text: "seven characters and press RETURN (DELETE fixes"),
                InstructionLine(role: .body, text: "mistakes, SPACE BAR abandons). A separate formatted"),
                InstructionLine(role: .body, text: "disc was needed since the game disc is write-protected."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .accent, text: "macOS Edition: Cleared chambers auto-save, and you"),
                InstructionLine(role: .accent, text: "can visit any room via VIEW > CHAMBER SELECT.")
            ]
        ),

        // Page 8: Using the Icons — II (BBC BASIC lines 580-640)
        InstructionPage(
            title: "USING THE ICONS — II",
            subtitle: "SOUND, QUESTION MARK & EXCLAMATION ICONS",
            lines: [
                InstructionLine(role: .heading, text: "Sound Icon:"),
                InstructionLine(role: .body, text: "Toggles the sound effects. A dot is present in the"),
                InstructionLine(role: .body, text: "top-left corner of the Icon if sound is on."),
                InstructionLine(role: .accent, text: "macOS shortcut: M or F3 toggles Sound at any time.)"),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .heading, text: "Question Mark Icon (?):"),
                InstructionLine(role: .body, text: "On BBC Micro, prompts 'Enter password' so you can"),
                InstructionLine(role: .body, text: "type a section password and jump straight there."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .heading, text: "Exclamation Mark Icon (!):"),
                InstructionLine(role: .body, text: "Gives information about your current situation:"),
                InstructionLine(role: .body, text: "press once for the current room password, or twice"),
                InstructionLine(role: .body, text: "to list all sixteen sections and completed status."),
                InstructionLine(role: .accent, text: "(macOS shortcut: H or F9 toggles Chamber Hint.)")
            ]
        ),

        // Page 9: Character & Object Icons (BBC BASIC lines 660-700)
        InstructionPage(
            title: "CHARACTER & OBJECT ICONS",
            subtitle: "METAMORPHOSIS & PICKING UP ITEMS",
            lines: [
                InstructionLine(role: .heading, text: "Character Icons (Cat / Monkey / Wizard / Duck):"),
                InstructionLine(role: .body, text: "These Icons control the wizard's power of"),
                InstructionLine(role: .body, text: "metamorphosis. To change into a cat for example,"),
                InstructionLine(role: .body, text: "select the Cat Icon (or press 1-4 / Tab / Morph Wheel)."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .heading, text: "Object Icons:"),
                InstructionLine(role: .body, text: "During the game you will come across various objects"),
                InstructionLine(role: .body, text: "that can be held and used. Only the Wizard can carry"),
                InstructionLine(role: .body, text: "or activate objects."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "Walk up to an object and collect it with E / Return"),
                InstructionLine(role: .body, text: "(or □ / X on controller). While standing still as the"),
                InstructionLine(role: .body, text: "Wizard, press Use again to activate the held item.")
            ]
        ),

        // Page 10: Objects & Spell Fragments (BBC BASIC lines 720-760)
        InstructionPage(
            title: "OBJECTS & SPELL FRAGMENTS",
            subtitle: "SOLVING PUZZLES & COMPLETING CHAMBERS",
            lines: [
                InstructionLine(role: .body, text: "What happens next depends on the nature of the"),
                InstructionLine(role: .body, text: "object. It may fly into the air, burst into flames"),
                InstructionLine(role: .body, text: "or do something quite different or nothing at all."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .body, text: "You can walk and jump as normal while holding an"),
                InstructionLine(role: .body, text: "object, and if you need to drop or set it aside you"),
                InstructionLine(role: .body, text: "can drop it cleanly onto the chamber floor (Q / C / ○)."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .heading, text: "Spell Fragments:"),
                InstructionLine(role: .body, text: "The spell fragments are objects like any other,"),
                InstructionLine(role: .body, text: "except that when you reclaim and carry one into the"),
                InstructionLine(role: .body, text: "archway portal, you are transported to the next"),
                InstructionLine(role: .body, text: "section of the cavern."),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .accent, text: "Collect all sixteen fragments to break the spell!")
            ]
        ),

        // Page 11: macOS & Gamepad Controls
        InstructionPage(
            title: "MACOS & CONTROLLER CONTROLS",
            subtitle: "KEYBOARD, PS5 DUALSENSE & XBOX WIRELESS",
            lines: [
                InstructionLine(role: .heading, text: "Keyboard Controls (Modern & Classic BBC):"),
                InstructionLine(role: .mono, text: "  Move / Climb   : Arrows, WASD, or BBC Z / X"),
                InstructionLine(role: .mono, text: "  Jump / Flap    : Space (or Return while moving)"),
                InstructionLine(role: .mono, text: "  Pickup / Use   : E or Return   | Drop: Q or C"),
                InstructionLine(role: .mono, text: "  Morph Form     : Keys 1-4 / Tab (0 cost if locked)"),
                InstructionLine(role: .mono, text: "  Room / Display : R Reset · H/F9 Hint · G/F12 Mode · M/F3 Mute"),
                InstructionLine(role: .mono, text: "  BBC F-Keys     : F5 Manual · F6 Controls · F7 Chambers · F8 Control"),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .heading, text: "PS5 DualSense / DualShock & Xbox One:"),
                InstructionLine(role: .mono, text: "  Move / Climb   : Left Stick or D-Pad"),
                InstructionLine(role: .mono, text: "  Jump / Flap    : Cross (✕) / A"),
                InstructionLine(role: .mono, text: "  Pickup / Use   : Square (□) / X  | Drop: Circle (○) / B"),
                InstructionLine(role: .mono, text: "  Morph Wheel    : Hold L1/R1 (LB/RB) + Stick -> Release"),
                InstructionLine(role: .mono, text: "  Quick Morph    : L2 (LT) + △/○/□/✕  (Y/B/X/A)"),
                InstructionLine(role: .mono, text: "  System         : Options/Menu = Mode (Hold = Reset)"),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .accent, text: "Zero-Waste Wheel: Releasing on center, current form,"),
                InstructionLine(role: .accent, text: "or a locked form spends 0 transformations.")
            ]
        ),

        // Page 12: Chamber Passwords (BBC BASIC lines 790-810)
        InstructionPage(
            title: "CHAMBER PASSWORDS",
            subtitle: "ORIGINAL 1986 SECTION CODES (A - P)",
            lines: [
                InstructionLine(role: .body, text: "In the original BBC version, entering these codes via"),
                InstructionLine(role: .body, text: "the [?] Icon (or F7 Chambers) warped to any section:"),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .mono, text: "  A - BALLOONACY           I - DUCK-EGG-BLUES"),
                InstructionLine(role: .mono, text: "  B - DRIPPING-STUFF       J - PAVLOV-WAS-HERE"),
                InstructionLine(role: .mono, text: "  C - SEE-SWORD            K - TENDER-HOOKS"),
                InstructionLine(role: .mono, text: "  D - GNU-PROBLEM          L - BABBOONACY"),
                InstructionLine(role: .mono, text: "  E - WHIP-IT              M - APPLESOURCE"),
                InstructionLine(role: .mono, text: "  F - SAXOPHOBIA           N - HAMSTER-JAM"),
                InstructionLine(role: .mono, text: "  G - DOWN-AND-OUT         O - FIRE-WORKS"),
                InstructionLine(role: .mono, text: "  H - FOLLOW-ME            P - TIME-FLIES"),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .subheading, text: "  ABANDON GAME - QUIT"),
                InstructionLine(role: .spacer, text: ""),
                InstructionLine(role: .accent, text: "On macOS you can also open any chamber directly"),
                InstructionLine(role: .accent, text: "from the menu bar: VIEW > CHAMBER SELECT.")
            ]
        )
    ]
}
