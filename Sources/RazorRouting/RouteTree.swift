import RazorHTTP

/// Renders registered routes as a tree of paths and sub-paths.
struct RouteTree {
    private final class Node {
        let segment: String
        var methods: [HTTPMethod] = []
        var children: [String: Node] = [:]
        var order: [String] = []

        init(segment: String) {
            self.segment = segment
        }

        func child(_ segment: String) -> Node {
            if let existing = children[segment] {
                return existing
            }
            let node = Node(segment: segment)
            children[segment] = node
            order.append(segment)
            return node
        }
    }

    private let root = Node(segment: "/")
    private var isEmpty = true

    init(routes: [Route]) {
        for route in routes {
            isEmpty = false
            var node = root
            for segment in route.path.split(separator: "/", omittingEmptySubsequences: true) {
                node = node.child(String(segment))
            }
            node.methods.append(route.method)
        }
    }

    func render() -> String {
        guard !isEmpty else {
            return "No routes registered."
        }

        var lines = ["/" + methodsLabel(for: root)]
        appendChildren(of: root, prefix: "", to: &lines)
        return lines.joined(separator: "\n")
    }

    private func appendChildren(of node: Node, prefix: String, to lines: inout [String]) {
        for (index, segment) in node.order.enumerated() {
            guard let child = node.children[segment] else {
                continue
            }

            let isLast = index == node.order.count - 1
            let connector = isLast ? "└── " : "├── "
            lines.append(prefix + connector + child.segment + methodsLabel(for: child))

            let childPrefix = prefix + (isLast ? "    " : "│   ")
            appendChildren(of: child, prefix: childPrefix, to: &lines)
        }
    }

    private func methodsLabel(for node: Node) -> String {
        guard !node.methods.isEmpty else {
            return ""
        }
        let methods = node.methods.map(\.rawValue).joined(separator: ", ")
        return " [\(methods)]"
    }
}
