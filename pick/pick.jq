# Where one platform's jobs run. Input: every registered runner. Arguments: $platform
# (<os>-<arch>), $pool, $arc and $k3sm (labels), $fallback (the GitHub-hosted runs-on value) and
# $self (the name of the runner picking).
#
# ONLINE decides, never busy: a busy runner is queued for, not routed around.
# An ARC runner matches by its scale set's label ($arc, $k3sm) where the listing shows it. Today
# GitHub lists ARC runners with no labels at all, so they are also found by ARC's name for them,
# <scale set>-runner-<suffix>, where the scale sets are arc-<repository> and, on the Mac,
# arc-k3sm-<repository>.

def has_label($l): any((.labels // [])[]; (.name | ascii_downcase) == ($l | ascii_downcase));
def scale_set_runner($prefix):
  (has_label("self-hosted") | not) and (.name | test("^" + $prefix + "[a-z0-9-]+-runner-[a-z0-9]+$"));

# The runner picking counts as idle: it is done before the job it picks for starts.
def picked($runs_on; $where; $matches):
  { runs_on: $runs_on, where: $where,
    online: ($matches | length),
    idle: ([$matches[] | select(.busy == false or .name == $self)] | length) };

($platform | split("-")) as [$os, $arch]
| ({ x64: "X64", arm64: "ARM64" }[$arch]) as $arch_label
| [.[] | select(.status == "online")] as $online
# 1. The Docker (and native) pool. Every label counted on goes into runs-on, or GitHub could place
#    the job on a runner of another OS or architecture.
| [$online[] | select(has_label("self-hosted") and has_label($pool) and has_label($os) and has_label($arch_label))] as $docker
# 2. ARC in the k3s cluster: Linux x64 only.
| [$online[] | select($platform == "linux-x64" and
    (has_label($arc) or
     (scale_set_runner("arc-") and (scale_set_runner("arc-k3sm-") | not) and (has_label($k3sm) | not))))] as $in_cluster
# 3. ARC on k3sm on the Mac: macOS arm64 only.
| [$online[] | select($platform == "macos-arm64" and (has_label($k3sm) or scale_set_runner("arc-k3sm-")))] as $on_mac
| if ($docker | length) > 0 then picked(["self-hosted", $pool, $os, $arch_label]; "self-hosted"; $docker)
  elif ($in_cluster | length) > 0 then picked([$arc]; "arc"; $in_cluster)
  elif ($on_mac | length) > 0 then picked([$k3sm]; "arc-k3sm"; $on_mac)
  else picked($fallback; "github-runner"; [])
  end
| . + { tag: ($arch + ", " + .where), available: (.where != "github-runner") }
