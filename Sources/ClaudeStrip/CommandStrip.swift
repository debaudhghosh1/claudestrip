import AppKit

/// The swipeable strip of slash commands. Tapping one types it into the
/// terminal in front: sent at once, or left for you to finish when you
/// usually give it arguments.
final class CommandStrip: NSObject, NSScrubberDataSource, NSScrubberDelegate, NSScrubberFlowLayoutDelegate {
    private static let itemIdentifier = NSUserInterfaceItemIdentifier("dev.claudestrip.command")
    private static let itemFont = NSFont.systemFont(ofSize: 15)
    private static let itemSpacing: CGFloat = 6
    /// Below this the Touch Bar would rather drop other items than shrink it.
    private static let minimumWidth: CGFloat = 120

    let commands: [SlashCommand]

    init(commands: [SlashCommand]) {
        self.commands = commands
    }

    /// The strip's view. It holds this object only weakly: keep it alive
    /// while the view is on the bar.
    func makeScrubber() -> NSScrubber {
        let layout = NSScrubberFlowLayout()
        layout.itemSpacing = Self.itemSpacing
        let scrubber = NSScrubber()
        scrubber.scrubberLayout = layout
        scrubber.mode = .free
        scrubber.selectionBackgroundStyle = .roundedBackground
        scrubber.backgroundColor = NSColor.darkGray.withAlphaComponent(0.5)
        scrubber.register(NSScrubberTextItemView.self, forItemIdentifier: Self.itemIdentifier)
        scrubber.dataSource = self
        scrubber.delegate = self
        // Stretches over the free space, up to what the commands need. No
        // preferred width: the Touch Bar takes that as the minimum and drops
        // other items to make room.
        let commandsWidth = commands.indices.reduce(CGFloat(0)) { width, index in
            width + itemSize(at: index).width + Self.itemSpacing
        }
        scrubber.widthAnchor.constraint(greaterThanOrEqualToConstant: min(commandsWidth, Self.minimumWidth)).isActive = true
        scrubber.widthAnchor.constraint(lessThanOrEqualToConstant: commandsWidth).isActive = true
        return scrubber
    }

    func numberOfItems(for scrubber: NSScrubber) -> Int {
        commands.count
    }

    func scrubber(_ scrubber: NSScrubber, viewForItemAt index: Int) -> NSScrubberItemView {
        let view = scrubber.makeItem(withIdentifier: Self.itemIdentifier, owner: nil) as! NSScrubberTextItemView
        view.title = commands[index].name
        return view
    }

    func scrubber(_ scrubber: NSScrubber, layout: NSScrubberFlowLayout, sizeForItemAt itemIndex: Int) -> NSSize {
        itemSize(at: itemIndex)
    }

    func scrubber(_ scrubber: NSScrubber, didSelectItemAt selectedIndex: Int) {
        let command = commands[selectedIndex]
        if command.takesArguments {
            KeySender.type(command.name + " ")
        } else {
            KeySender.type(command.name, pressReturn: true)
        }
        // Deselect so tapping the same command again fires again.
        scrubber.selectedIndex = -1
    }

    private func itemSize(at index: Int) -> NSSize {
        let width = (commands[index].name as NSString).size(withAttributes: [.font: Self.itemFont]).width
        return NSSize(width: width + 24, height: 30)
    }
}
