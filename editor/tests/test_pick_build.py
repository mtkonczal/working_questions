"""Build selection order shared by every adapter: newest reference month, then a real build over a rehearsal for the same month."""
import unittest

from editor import service
from editor.adapters.base import BuildRef


def ref(build_id, month, built_at, rehearsal):
    r = BuildRef(build_id=build_id, run_id="run-x", reference_month=month, built_at=built_at)
    r.rehearsal = rehearsal
    return r


class PickBuildTests(unittest.TestCase):
    def test_real_build_beats_a_later_rehearsal_of_the_same_month(self):
        real = ref("build-20261125T191632Z-c5a8", "2026-10", "2026-11-25T19:16:32Z", False)
        practice = ref("build-20261211T000156Z-915f", "2026-10", "2026-12-11T00:01:56Z", True)
        for name in ("pce", "eci", "gdp", "jolts", "cpi"):
            with self.subTest(adapter=name):
                self.assertIs(service.ADAPTERS[name].pick_build([practice, real]), real)

    def test_newer_month_still_wins_even_as_a_rehearsal(self):
        # release.py refuses to rehearse a month newer than the newest real build, because this ordering would make it "newest".
        real = ref("build-20261125T191632Z-c5a8", "2026-10", "2026-11-25T19:16:32Z", False)
        practice = ref("build-20261211T000156Z-915f", "2026-11", "2026-12-11T00:01:56Z", True)
        self.assertIs(service.ADAPTERS["pce"].pick_build([real, practice]), practice)

    def test_among_real_builds_the_latest_built_wins(self):
        a = ref("build-20261125T191632Z-c5a8", "2026-10", "2026-11-25T19:16:32Z", False)
        b = ref("build-20261126T101010Z-aaaa", "2026-10", "2026-11-26T10:10:10Z", False)
        self.assertIs(service.ADAPTERS["pce"].pick_build([b, a]), b)


if __name__ == "__main__":
    unittest.main()
