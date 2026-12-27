#!/usr/bin/env python3
"""Unit tests for tools/gordon_facts.py."""

import pathlib
import sys
import unittest

HERE = pathlib.Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import gordon_facts as gf


class RealSources(unittest.TestCase):
    def test_jumptable_entries_and_aliases(self):
        jumps = gf.parse_jumptable()
        self.assertGreater(len(jumps), 0)
        self.assertEqual(jumps["kPrintChar"]["address"], 0xE003)
        alias = [r for r in jumps.values() if r["alias"]]
        self.assertGreater(len(alias), 0)
        for rec in alias:
            self.assertIn(rec["alias"], jumps)
            self.assertEqual(jumps[rec["alias"]]["address"], rec["address"])

    def test_syscalls_and_header(self):
        calls = gf.parse_syscalls()
        self.assertEqual(calls["SYS_EXIT"], 0)
        self.assertEqual(calls["SYS_THREADSPAWN"], 12)
        consts = gf.header_consts()
        self.assertEqual(consts["TASK_ABI"], 10)
        libs, kf = gf.header_lib_and_kf()
        self.assertEqual(libs["LIB_STDIO"], 14)
        self.assertIn("KF_RELOCATABLE", kf)
        ids = gf.lib_ids()
        self.assertEqual(ids, libs)

    def test_library_tables(self):
        tables = gf.lib_tables()
        self.assertEqual(tables.names[0], "LIB_TIME")
        self.assertEqual(tables.names[-1], "LIB_RESERVED23")
        self.assertEqual(len(tables.names), len(tables.entry_counts))
        self.assertEqual(len(tables.names), len(tables.eager))
        self.assertEqual(sum(tables.entry_counts), len(tables.call_rows))
        self.assertEqual(tables.entry_to_library["kCrtPrintf"], "LIB_STDIO")
        self.assertEqual(len(tables.library_entries["LIB_STDIO"]), 8)

    def test_facts_view(self):
        view = gf.facts_view()
        self.assertEqual(view["lib_ids"]["LIB_STDIO"], 14)
        self.assertEqual(view["lib_count"], 24)
        self.assertEqual(view["lib_names"][0], "LIB_TIME")
        self.assertEqual(len(view["call_rows"]), sum(view["entry_counts"]))
        self.assertEqual(view["header_consts"]["TASK_ABI"], 10)
        self.assertEqual(view["main_consts"]["LIB_CALLS_USED"], 73)
        self.assertEqual(view["jumptable"]["kPrintChar"]["address"], "E003")
        self.assertIsNone(view["jumptable"]["kPrintChar"]["alias"])
        self.assertIsNotNone(view["jumptable"]["kAllocBitmap"]["alias"])

    def test_specs_shims_manifest(self):
        rows = gf.gos_spec_rows()
        self.assertGreater(len(rows), 0)
        self.assertTrue(all(r["shape"] in gf.SHAPES for r in rows))
        bindings = gf.libc_bindings()
        self.assertEqual(bindings["_printf"], "kCrtPrintf")
        shims = gf.shim_exports()
        self.assertIn("_kStrlen", shims)
        tasks = gf.manifest_tasks()
        names = {t["name"] for t in tasks}
        self.assertIn("hello", names)
        self.assertIn("stdio", names)


class MalformedSources(unittest.TestCase):
    def test_jumptable_duplicate(self):
        with self.assertRaises(gf.FactsError):
            gf.parse_jumptable(".const kA = $1000\n.const kA = $1001\n")

    def test_jumptable_unresolved_alias(self):
        with self.assertRaises(gf.FactsError):
            gf.parse_jumptable(".const kA = $1000\n.const kB = kMissing\n")

    def test_jumptable_alias_cycle(self):
        with self.assertRaises(gf.FactsError):
            gf.parse_jumptable(".const kA = kB\n.const kB = kA\n")

    def test_syscall_duplicate(self):
        with self.assertRaises(gf.FactsError):
            gf.parse_syscalls(".const SYS_X = 1\n.const SYS_X = 2\n")

    def test_numeric_const_duplicate(self):
        with self.assertRaises(gf.FactsError):
            gf.parse_numeric_consts(".const A = 1\n.const A = 2\n")

    def test_lib_tables_missing_or_mismatched(self):
        with self.assertRaises(gf.FactsError):
            gf.lib_tables("libNameLo:\n no rows\nlibNameHi:\n")
        with self.assertRaises(gf.FactsError):
            gf.lib_tables(
                "libNameLo:\n .byte <libNameOne\nlibNameHi:\n"
                "libEntryCount:\n .byte 2\n"
                "libEager:\n .byte 0\n"
                "libJumpLo:\n .byte <kA\nlibJumpHi:\n")

    def test_invalid_lib_ids(self):
        with self.assertRaises(gf.FactsError):
            gf.lib_ids(".const LIB_A = 1\n.const LIB_COUNT = 1\n")

    def test_gos_spec_invalid(self):
        with self.assertRaises(gf.FactsError):
            gf.gos_spec_rows("kOnlyTwo columns\n")
        with self.assertRaises(gf.FactsError):
            gf.gos_spec_rows("kFoo nope - void f(void);\n")
        with self.assertRaises(gf.FactsError):
            gf.gos_spec_rows("kFoo shim - \n")

    def test_libc_spec_invalid_and_duplicates(self):
        with self.assertRaises(gf.FactsError):
            gf.libc_spec_rows("_bad row here\n")
        with self.assertRaises(gf.FactsError):
            gf.libc_bindings("_x kA\n_x kB\n")

    def test_manifest_invalid(self):
        with self.assertRaises(gf.FactsError):
            gf.manifest_tasks("{not json")
        with self.assertRaises(gf.FactsError):
            gf.manifest_tasks('{"tasks": [{"source": "x"}]}')
        with self.assertRaises(gf.FactsError):
            gf.manifest_tasks('{"tasks": "not a list"}')


if __name__ == "__main__":
    unittest.main()
