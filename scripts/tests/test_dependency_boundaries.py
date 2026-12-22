"""Exercise the boundary checker against disposable SwiftPM packages."""

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


CHECKER = Path(__file__).resolve().parents[1] / "check-dependency-boundaries"


class DependencyBoundariesTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.package = Path(directory.name)

    def fixture(self, targets, sources):
        declarations = ",\n".join(targets)
        (self.package / "Package.swift").write_text(f"""// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Fixture", targets: [
{declarations}
])
""")
        for path, contents in sources.items():
            destination = self.package / path
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_text(contents)

    def check(self, status, *diagnostics):
        result = subprocess.run(
            [sys.executable, str(CHECKER), str(self.package)],
            capture_output=True, text=True,
        )
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, status, output)
        for diagnostic in diagnostics:
            self.assertIn(diagnostic, output)

    def test_valid_package(self):
        self.fixture([
            '.target(name: "SearchPluginAPI")',
            '.target(name: "DevToolsLite", dependencies: ["SearchPluginAPI"])',
            '.target(name: "DevToolsFull", dependencies: ["SearchPluginAPI"])',
            '.target(name: "SearchSuggestions")',
            '.executableTarget(name: "Search", dependencies: ["SearchPluginAPI", "SearchSuggestions"])',
            '.testTarget(name: "SearchTests", dependencies: ["Search", "SearchSuggestions"])',
        ], {
            "Sources/SearchPluginAPI/API.swift": "import WebKit\n",
            "Sources/DevToolsLite/Lite.swift": "import AppKit\n",
            "Sources/DevToolsFull/Full.swift": "import SwiftUI\n",
            "Sources/Search/main.swift": "import SwiftUI\n",
            "Tests/SearchTests/Tests.swift": "@testable import Search\nimport AppKit\n",
            "Sources/SearchSuggestions/Rules.swift": "import Foundation\n",
        })
        self.check(0, "Dependency boundaries passed")

    def test_library_cannot_depend_on_search(self):
        self.fixture([
            '.executableTarget(name: "Search")',
            '.target(name: "Feature", dependencies: [.target(name: "Search")])',
        ], {
            "Sources/Search/main.swift": "print(1)\n",
            "Sources/Feature/Feature.swift": "import Search\n",
        })
        self.check(1, "Feature -> Search", "Remove")

    def test_dependency_cycle(self):
        self.fixture([
            '.target(name: "First", dependencies: ["Second"])',
            '.target(name: "Second", dependencies: [.target(name: "Third")])',
            '.target(name: "Third", dependencies: ["First"])',
        ], {
            f"Sources/{name}/Rule.swift": "import Foundation\n"
            for name in ("First", "Second", "Third")
        })
        self.check(1, "First -> Second -> Third -> First", "Break")

    def test_domain_framework_imports_in_all_branches(self):
        self.fixture(['.target(name: "SearchSuggestions", path: "Rules")'], {
            "Rules/Nested/Query.swift": """import Foundation
#if os(Linux)
@_exported import SwiftUI
#elseif canImport(AppKit)
public import AppKit
#else
@preconcurrency import struct WebKit.WKFrameInfo
#endif
""",
        })
        self.check(1, "SearchSuggestions", "Rules/Nested/Query.swift:3", "SwiftUI",
                   "Rules/Nested/Query.swift:5", "AppKit", "Rules/Nested/Query.swift:7", "WebKit",
                   "Move")

    def test_domain_cannot_import_the_executable(self):
        # An undeclared import can still compile when Search's module is
        # already in the build directory, so the graph check alone misses it.
        self.fixture(['.target(name: "SearchSuggestions")', '.executableTarget(name: "Search")'], {
            "Sources/Search/main.swift": "print(1)\n",
            "Sources/SearchSuggestions/Rules.swift": "import Foundation\n@testable import Search\n",
        })
        self.check(1, "Rules.swift:2", "SearchSuggestions imports Search")

    def test_repository_checks_its_domain_target(self):
        self.package = CHECKER.parents[1]
        self.check(0, "domain: SearchSuggestions")

    def test_comments_strings_and_excluded_sources_are_allowed(self):
        self.fixture(['.target(name: "SearchSuggestions", exclude: ["Excluded.swift"])'], {
            "Sources/SearchSuggestions/Rules.swift": '''// import AppKit
/* import SwiftUI
   /* nested comment */
   import WebKit
*/
import /* AppKit */ Foundation
let example = "import AppKit"
let raw = #"import SwiftUI"#
let interpolated = "\\(String("import AppKit"))"
let multiline = """
import WebKit
"""
''',
            "Sources/SearchSuggestions/Excluded.swift": "import WebKit\n",
        })
        self.check(0, "Dependency boundaries passed")

    def test_missing_manifest(self):
        self.check(2, "input error", "Package.swift")

    def test_missing_domain_sources(self):
        self.fixture(['.target(name: "SearchSuggestions")'], {})
        self.check(2, "input error", "SearchSuggestions")

    def test_missing_explicit_domain_source(self):
        self.fixture(['.target(name: "SearchSuggestions", sources: ["Good.swift", "Missing.swift"])'], {
            "Sources/SearchSuggestions/Good.swift": "import Foundation\n",
        })
        self.check(2, "input error", "SearchSuggestions", "Missing.swift")

    def test_missing_explicit_target_dependency(self):
        self.fixture(['.target(name: "Feature", dependencies: [.target(name: "Missing")])'], {
            "Sources/Feature/Feature.swift": "import Foundation\n",
        })
        self.check(2, "input error", "Feature -> Missing")

    def test_missing_by_name_dependency_without_external_packages(self):
        self.fixture(['.target(name: "Feature", dependencies: ["Missing"])'], {
            "Sources/Feature/Feature.swift": "import Foundation\n",
        })
        self.check(2, "input error", "Feature -> Missing")


if __name__ == "__main__":
    unittest.main()
