import ../stint, std/[times, monotimes, random]

template bench(desc: string, body: untyped) =
  let start = getMonoTime()
  body
  let stop = getMonoTime()
  echo desc,": ", inMilliseconds(stop-start), " ms"

# Warmup on normal int to ensure max CPU freq
# Complex enough that the compiler doesn't optimize it away

proc warmup() =
  var foo = 123
  bench "Warmup":
    for i in 0 ..< 10_000_000:
      foo += i*i mod 456
      foo = foo mod 789

warmup()
####################################

let a = [123'u64, 123'u64, 123'u64, 123'u64]
let m = [456'u64, 456'u64, 456'u64, 45'u64]

proc add_stint(a, m: array[4, uint64]) =
  let aU256 = cast[StUint[256]](a)
  let mU256 = cast[StUint[256]](m)

  bench "Add (stint)":
    var foo = aU256
    for i in 0 ..< 100_000_000:
      foo += mU256
      foo += aU256

proc mul_stint(a, m: array[4, uint64]) =
  let aU256 = cast[StUint[256]](a)
  let mU256 = cast[StUint[256]](m)

  bench "Mul (stint)":
    var foo = aU256
    for i in 0 ..< 100_000_000:
      foo += (foo * foo)

proc mod_stint(a, m: array[4, uint64]) =
  let aU256 = cast[StUint[256]](a)
  let mU256 = cast[StUint[256]](m)

  bench "Mod (stint)":
    var foo = aU256
    for i in 0 ..< 100_000_000:
      foo += (foo * foo) mod mU256

proc mulmod_stint(a, m: array[4, uint64]) =
  let aU256 = cast[StUint[256]](a)
  let mU256 = cast[StUint[256]](m)

  bench "Modmul (stint)":
    var foo = aU256
    for i in 0 ..< 100_000_000:
      foo += mulmod(aU256, aU256, mU256)

proc bench_leadingzeros(desc: string, values: array[8, StUint[256]]) =
  bench desc:
    var acc = 0
    for i in 0 ..< 100_000_000:
      acc += leadingZeros(values[i mod values.len])
    # Use the accumulator so the compiler can't eliminate the loop as dead code
    if acc == low(int): echo "unreachable"

proc leadingzeros_stint() =
  # Two workloads, side by side:
  # - zero-heavy: zeros and values that fit in the lowest limb, so the scan
  #   walks several all-zero limbs before hitting the first non-zero one (or
  #   runs out of limbs). That is the path the implementation is shaped for:
  #   a bare test per zero limb and a single hardware count-leading-zeros.
  # - mixed: large values (most-significant limb set), small values and zero.
  #   Values with the top limb set exit after one limb, so this workload does
  #   not discriminate between implementations.
  # Filled at runtime (not compile-time constants) so the compiler can't
  # specialise the loop per-value; real StUint values are runtime values.
  var rnd = initRand(0)

  var zeroHeavy: array[8, StUint[256]]
  for i in 0 ..< 6: # zero: every limb is zero
    zeroHeavy[i] = default(StUint[256])
  for i in 6 ..< 8: # small: value fits in the lowest limb
    var limbs: array[4, uint64]
    limbs[0] = rand(rnd, uint64) or 1'u64
    zeroHeavy[i] = cast[StUint[256]](limbs)

  var mixed: array[8, StUint[256]]
  for i in 0 ..< 4: # large: most-significant limb set
    var limbs: array[4, uint64]
    for j in 0 ..< 3: limbs[j] = rand(rnd, uint64)
    limbs[3] = 0x8000_0000_0000_0000'u64 or rand(rnd, uint64)
    mixed[i] = cast[StUint[256]](limbs)
  for i in 4 ..< 7: # small: value fits in the lowest limb
    var limbs: array[4, uint64]
    limbs[0] = rand(rnd, uint64) or 1'u64
    mixed[i] = cast[StUint[256]](limbs)
  mixed[7] = default(StUint[256]) # zero

  bench_leadingzeros("LeadingZeros zero-heavy (stint)", zeroHeavy)
  bench_leadingzeros("LeadingZeros mixed (stint)", mixed)

# add_stint(a, m)
# mul_stint(a, m)
# mod_stint(a, m)

leadingzeros_stint()
mulmod_stint(a, m)

when defined(bench_ttmath):
  # need C++
  import ttmath, ../tests/ttmath_compat

  proc add_ttmath(a, m: array[4, uint64]) =
    let aU256 = a.astt()
    let mU256 = m.astt()

    bench "Add (ttmath)":
      var foo = aU256
      for i in 0 ..< 100_000_000:
        foo += mU256
        foo += aU256

  proc mul_ttmath(a, m: array[4, uint64]) =
    let aU256 = a.astt()
    let mU256 = m.astt()

    bench "Mul (ttmath)":
      var foo = aU256
      for i in 0 ..< 100_000_000:
        foo += (foo * foo)

  proc mod_ttmath(a, m: array[4, uint64]) =
    let aU256 = a.astt()
    let mU256 = m.astt()

    bench "Mod (ttmath)":
      var foo = aU256
      for i in 0 ..< 100_000_000:
        foo += (foo * foo) mod mU256

  add_ttmath(a, m)
  mul_ttmath(a, m)
  mod_ttmath(a, m)
