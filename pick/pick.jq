# Where one platform's jobs run. Input: every registered runner. Arguments: $platform
# (<os>-<arch>), $pool, $arc and $k3sm (labels), $fallback (the GitHub-hosted runs-on value),
# $hosted (true: GitHub's runners may be used), $can_list (false: there was no token, so the input
# is empty and says nothing) and $self (the name of the runner picking).
#
# An online runner wins; a busy one is queued for, not routed around.
# Unless $hosted, a runner that is registered but offline is queued for too, and where the homelab
# has pools (linux-x64, macos-arm64) a platform with no runner listed is queued for by its scale
# set's label: an ARC runner takes one job, so for a moment none may be listed. Without $can_list
# those platforms give where "none", which the caller of this fails on.
# An ARC runner matches by its scale set's label ($arc, $k3sm) where the listing shows it. Today
# GitHub lists ARC runners with no labels at all, so they are also found by ARC's name for them,
# <scale set>-runner-<suffix>, where the scale sets are arc-<repository> and, on the Mac,
# arc-k3sm-<repository>.

def has_label($l): any((.labels // [])[]; (.name | ascii_downcase) == ($l | ascii_downcase));
def scale_set_runner($prefix):
  (has_label("self-hosted") | not) and (.name | test("^" + $prefix + "[a-z0-9-]+-runner-[a-z0-9]+$"));

# The runner picking counts as idle: it is done before the job it picks for starts.
def picked($runs_on; $where; $matches):
  [$matches[] | select(.status == "online")] as $up
  | { runs_on: $runs_on, where: $where,
      registered: ($matches | length),
      online: ($up | length),
      idle: ([$up[] | select(.busy == false or .name == $self)] | length) };

# The self-hosted choice among the runners given, or null.
def self_hosted($os; $arch_label):
  . as $runners
  # 1. The Docker (and native) pool. Every label counted on goes into runs-on, or GitHub could
  #    place the job on a runner of another OS or architecture.
  | [$runners[] | select(has_label("self-hosted") and has_label($pool) and has_label($os) and has_label($arch_label))] as $docker
  # 2. ARC in the k3s cluster: Linux x64 only.
  | [$runners[] | select($platform == "linux-x64" and
      (has_label($arc) or
       (scale_set_runner("arc-") and (scale_set_runner("arc-k3sm-") | not) and (has_label($k3sm) | not))))] as $in_cluster
  # 3. ARC on k3sm on the Mac: macOS arm64 only.
  | [$runners[] | select($platform == "macos-arm64" and (has_label($k3sm) or scale_set_runner("arc-k3sm-")))] as $on_mac
  | if ($docker | length) > 0 then picked(["self-hosted", $pool, $os, $arch_label]; "self-hosted"; $docker)
    elif ($in_cluster | length) > 0 then picked([$arc]; "arc"; $in_cluster)
    elif ($on_mac | length) > 0 then picked([$k3sm]; "arc-k3sm"; $on_mac)
    else null
    end;

($platform | split("-")) as [$os, $arch]
| ({ x64: "X64", arm64: "ARM64" }[$arch]) as $arch_label
| . as $all
| ([$all[] | select(.status == "online")] | self_hosted($os; $arch_label))
  // (if $hosted then null else ($all | self_hosted($os; $arch_label)) end)
  // (if $hosted or ($platform != "linux-x64" and $platform != "macos-arm64")
      then picked($fallback; "github-runner"; [])
      elif $can_list | not then picked(null; "none"; [])
      elif $platform == "linux-x64" then picked([$arc]; "arc"; [])
      else picked([$k3sm]; "arc-k3sm"; [])
      end)
| . + { tag: ($arch + ", " + .where), available: (.online > 0) }
