"""Exercise the advisory report and strict lint against disposable repositories."""

from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
REPORT = ROOT / "scripts/report-complexity"
SWIFTLINT = ROOT / ".build/swift-tools/swiftlint"


class ComplexityReportTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.repo = Path(directory.name)
        shutil.copyfile(ROOT / ".swiftlint-complexity.yml", self.repo / ".swiftlint-complexity.yml")
        self.git("init", "--quiet")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        self.write("Base.swift", "struct Base {}\n")
        self.commit()

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.repo, check=True, capture_output=True)

    def commit(self):
        self.git("add", ".")
        self.git("commit", "--quiet", "--allow-empty", "-m", "Fixture")

    def write(self, name, source):
        (self.repo / name).write_text(source)

    def report(self, base="HEAD", status=0):
        result = subprocess.run(
            [sys.executable, str(REPORT), "--base", base], cwd=self.repo,
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def test_thresholds_are_exclusive(self):
        for size in (399, 400, 401):
            self.write(f"File{size}.swift", "// comment\n" * size)
        for size in (249, 250, 251):
            self.write(f"Type{size}.swift", "struct Fixture {\n" +
                       "".join(f"    let member{i} = 0\n" for i in range(size)) + "}\n")
        for size in (49, 50, 51):
            self.write(f"Function{size}.swift", "func fixture() {\n" +
                       "    print(1)\n" * size + "}\n")
        for size in (9, 10, 11):
            self.write(f"Complexity{size}.swift", "func fixture(_ value: Int) {\n" +
                       "".join(f"    if value == {i} {{ print(value) }}\n" for i in range(size)) + "}\n")
        self.commit()
        report = self.report()
        for name, rule, value in (("File401", "file_length", 401),
                                  ("Type251", "type_body_length", 251),
                                  ("Function51", "function_body_length", 51),
                                  ("Complexity11", "cyclomatic_complexity", 11)):
            self.assertRegex(report, rf"{name}\.swift:\d+:\d+.*{rule}.*{value}")
        for name in ("File399", "File400", "Type249", "Type250", "Function49",
                     "Function50", "Complexity9", "Complexity10"):
            self.assertNotIn(f"{name}.swift", report)

    def test_new_findings_and_inherited_findings_are_both_published(self):
        old_function = "func old() {\n" + "    print(1)\n" * 51 + "}\n"
        new_function = "func new() {\n" + "    print(1)\n" * 51 + "}\n"
        self.write("Functions.swift", old_function)
        self.write("LongFile.swift", "// comment\n" * 401)
        self.commit()
        self.write("Functions.swift", "// inserted line\n" + old_function + new_function)
        self.write("LongFile.swift", "// comment\n" * 402)
        self.write("NewFile.swift", "// comment\n" * 401)
        report = self.report()
        new, inherited = report.split("## Inherited findings (2)")
        self.assertIn("## New findings (2)", new)
        self.assertIn("Functions.swift:55:1 [function_body_length]", new)
        self.assertIn("NewFile.swift:401:1 [file_length]", new)
        self.assertIn("Functions.swift:2:1 [function_body_length]", inherited)
        self.assertIn("LongFile.swift:402:1 [file_length]", inherited)
        self.assertIn("currently contains 402", inherited)

    def test_counting_conventions(self):
        self.write("Functions.swift", "func atLimit(_ value: Int) {\n" +
                   "    // comment\n\n    print(value)\n" * 50 + "}\n")
        self.write("Branches.swift", "func branches(_ value: Int) {\n" +
                   "".join(f"    if value == {i} {{ print(value) }}\n" for i in range(10)) +
                   "    switch value {\n" +
                   "".join(f"    case {i}: break\n" for i in range(12)) +
                   "    default: break\n    }\n}\n")
        self.write("Extension.swift", "extension Base {\n" +
                   "".join(f"    var member{i}: Int {{ 0 }}\n" for i in range(251)) + "}\n")
        self.write("Protocol.swift", "protocol Fixture {\n" +
                   "".join(f"    var member{i}: Int {{ get }}\n" for i in range(251)) + "}\n")
        report = self.report()
        self.assertNotIn("Functions.swift", report)
        self.assertNotIn("Branches.swift", report)
        self.assertIn("Extension.swift:1:1 [type_body_length]", report)
        self.assertIn("Protocol.swift:1:1 [type_body_length]", report)

    def test_same_signature_in_different_types_has_distinct_findings(self):
        def type_with_function(name, size):
            return (f"struct {name} {{\n    func run() {{\n" +
                    "        print(1)\n" * size + "    }\n}\n")

        self.write("Types.swift", type_with_function("First", 51) + type_with_function("Second", 49))
        self.commit()
        self.write("Types.swift", type_with_function("First", 49) + type_with_function("Second", 51))
        report = self.report()
        self.assertIn("## New findings (1)", report)
        self.assertIn("Types.swift:55:5 [function_body_length]", report)
        self.assertIn("## Inherited findings (0)", report)

    def strict_lint(self, status, diagnostic=None):
        result = subprocess.run(
            [str(SWIFTLINT), "lint", "--quiet", "--reporter", "github-actions-logging"],
            cwd=self.repo, capture_output=True, text=True,
        )
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, status, output)
        if diagnostic:
            self.assertIn(diagnostic, output)

    def test_advisory_only_findings_pass_but_strict_violations_fail(self):
        for name in (".swiftlint.yml", ".swiftlint-baseline.json"):
            shutil.copyfile(ROOT / name, self.repo / name)
        self.write("Review.swift", "func review() {\n" + "    print(1)\n" * 51 + "}\n")
        self.assertIn("## New findings (1)", self.report())
        self.strict_lint(0)
        self.write("Review.swift", "func review() {\n" + "    print(1)\n" * 61 + "}\n")
        self.assertIn("## New findings (1)", self.report())
        self.strict_lint(2, "function_body_length")
        self.write("Review.swift", "func value(_ input: Int?) -> Int { input! }\n")
        self.assertIn("## New findings (0)", self.report())
        self.strict_lint(2, "force_unwrapping")
        self.assertEqual((self.repo / ".swiftlint-baseline.json").read_bytes(),
                         (ROOT / ".swiftlint-baseline.json").read_bytes())

    def test_missing_base_fails_without_a_report(self):
        result = self.report(base="missing-revision", status=1)
        self.assertIn("Complexity report unavailable", result)
        self.assertNotIn("## New findings", result)


if __name__ == "__main__":
    unittest.main()
