## Interpreter for the Generalized Collatz Language
##
## A program is a single positive integer P:
##   P = 2^m × 3^a₀ × 5^z(b₀) × 7^a₁ × 11^z(b₁) × ...
##   where z is zigzag encoding (0,1,2,3,4,... ↔ 0,-1,1,-2,2,...)
##
## Execution: when n ≡ r (mod m),  n → ⌊(a_r·n + b_r) / m⌋
##   - halts when n reaches 1
##   - output is the number of steps taken from n ≡ 0 (mod m) ("counted steps")
##   - runtime error if n becomes ≤ 0
##   - m = 0 (P is odd) means no rules, i.e. the identity function
##
## Usage:
##   collatz run      <program> <n> [--trace] [--values] [--max=N]
##   collatz show     <program>
##   collatz encode   <m> <a0> <b0> <a1> <b1> ...
##   collatz fractran <p/q> <p/q> ...
##   collatz compile  <file.machine>
##
## <program> may be a decimal number such as 20669988108, or an expression
## such as 2^2*3*7^6*11^4 or 2^5*3^4+1 (the same goes for the input n).
## Prefix a file path with @ to read the number from a file: @multiply_program.txt
##
## Exit codes: 0 = reached 1 / 2 = cycle detected / 3 = undecided (step limit) / 1 = error

import std/[os, strutils, parseutils, options, math, sequtils]
import bigints

type
  Rule = object
    a, b: BigInt
  Program = object
    m: int
    rules: seq[Rule]
    leftover: BigInt       ## product of prime factors not used by any rule (1 if none)

let
  zero = 0.initBigInt
  one = 1.initBigInt

# ---------- primes ----------

proc firstPrimes(k: int): seq[int] =
  var c = 2
  while result.len < k:
    var isPrime = true
    for p in result:
      if p * p > c: break
      if c mod p == 0:
        isPrime = false
        break
    if isPrime: result.add c
    inc c

# ---------- zigzag ----------

proc unzigzag(e: int): BigInt =
  if e mod 2 == 0: initBigInt(e div 2) else: initBigInt(-((e + 1) div 2))

proc zigzag(b: BigInt): BigInt =
  if b >= zero: b * 2.initBigInt else: -(b * 2.initBigInt) - one

# ---------- number parsing ----------

proc parseBig(s: string): BigInt =
  let t = s.strip.replace("_", "")
  if t.len == 0: raise newException(ValueError, "empty number")
  initBigInt(t)

proc parseProduct(s: string): BigInt =
  result = one
  for term in s.split('*'):
    let parts = term.split('^')
    case parts.len
    of 1: result = result * parseBig(parts[0])
    of 2:
      var e: int
      if parseInt(parts[1], e) != parts[1].len or e < 0:
        raise newException(ValueError, "cannot read exponent: " & term)
      result = result * pow(parseBig(parts[0]), e)
    else: raise newException(ValueError, "cannot read expression: " & term)

proc parseProgramNumber(s: string): BigInt =
  ## accepts "20669988108", "2^2*3*7^6*11^4", "2^5*3^4+1", etc.
  ## "@path" reads the number (or expression) from a file instead. This avoids
  ## command-line length limits (32,767 characters on Windows).
  var text = s
  if text.startsWith("@"):
    let path = text[1..^1]
    if not fileExists(path):
      raise newException(ValueError, "file not found: " & path)
    text = readFile(path)
  text = text.multiReplace((" ", ""), ("\n", ""), ("\r", ""), ("\t", ""))
  if text.len == 0: raise newException(ValueError, "empty number")
  result = zero
  for t in text.split('+'):
    result = result + parseProduct(t)

# ---------- decode / encode ----------

proc countFactor(n: var BigInt, p: int): int =
  let bp = p.initBigInt
  while true:
    let (q, r) = divmod(n, bp)
    if r != zero: break
    n = q
    inc result

proc decode(P: BigInt): Program =
  if P <= zero:
    raise newException(ValueError, "a program must be a positive integer")
  var n = P
  result.m = countFactor(n, 2)
  let primes = firstPrimes(1 + 2 * result.m)
  for r in 0 ..< result.m:
    let ea = countFactor(n, primes[1 + 2*r])
    let eb = countFactor(n, primes[2 + 2*r])
    result.rules.add Rule(a: ea.initBigInt, b: unzigzag(eb))
  result.leftover = n

proc encode(m: int, pairs: seq[(BigInt, BigInt)]): BigInt =
  let primes = firstPrimes(1 + 2 * m)
  result = pow(2.initBigInt, m)
  for r, (a, b) in pairs:
    if a < zero: raise newException(ValueError, "a must be non-negative")
    let ea = toInt[int](a).get
    let eb = toInt[int](zigzag(b)).get
    result = result * pow(primes[1 + 2*r].initBigInt, ea) *
                      pow(primes[2 + 2*r].initBigInt, eb)

proc fromFractran(fracs: seq[(int, int)]): BigInt =
  ## Converts a FRACTRAN fraction list into a program number (Conway's correspondence).
  ## m = L, the lcm of the denominators. For each residue r, pick the first fraction p/q
  ## with q | r and set a_r = p·L/q, b_r = 0. Residues with no applicable fraction get
  ## a_r = L (the identity, so the run loops in place).
  ## Unreduced fractions also work: 210/5 means "if divisible by 5, multiply by 42".
  var L = 1
  for (p, q) in fracs:
    if p < 0 or q <= 0: raise newException(ValueError, "fractions need p ≥ 0 and q > 0")
    L = lcm(L, q)
  var pairs: seq[(BigInt, BigInt)]
  for r in 0 ..< L:
    var a = L
    for (p, q) in fracs:
      if r mod q == 0:
        a = p * (L div q)
        break
    pairs.add (a.initBigInt, zero)
  encode(L, pairs)

# ---------- compiling FRACTRAN with states ----------
#
# Read n as W·k + c (c = n mod W is the control state, k is the data).
# With modulus M = W·L (L = product of the register primes), n mod M = W·(k mod L) + c,
# so a single residue tells us both the state and which primes divide k.
#
# A rule that multiplies k by p/q in state c and moves to state c' is
#   a = M·p/q,  b = M·c' − a·c        → n → W·(k·p/q) + c'
# Because division floors, a negative b may be raised up to b + M − 1
# (closer to 0, which keeps the program number smaller).

type
  MachineRule = object
    p, q, next: int
  Machine = object
    w: int
    primes: seq[int]
    start, halt: int
    states: seq[seq[MachineRule]]   # states[c] = rules tried in order, top to bottom

proc parseMachine(text: string): Machine =
  result.w = -1
  result.start = -1
  result.halt = -1
  var rules: seq[(int, MachineRule)]
  for lineNo, raw in toSeq(text.splitLines):
    let line = raw.split('#')[0].strip
    if line.len == 0: continue
    let where = " (line " & $(lineNo + 1) & ")"
    let words = line.splitWhitespace
    case words[0]
    of "W": result.w = parseInt(words[1])
    of "start": result.start = parseInt(words[1])
    of "halt": result.halt = parseInt(words[1])
    of "primes":
      for w in words[1..^1]: result.primes.add parseInt(w)
    else:
      # e.g. 0: 5/3 -> 0
      let colon = line.find(':')
      let arrow = line.find("->")
      if colon < 0 or arrow < colon:
        raise newException(ValueError, "cannot read line" & where & ": " & line)
      let c = parseInt(line[0 ..< colon].strip)
      let frac = line[colon + 1 ..< arrow].strip.split('/')
      if frac.len != 2:
        raise newException(ValueError, "cannot read fraction" & where & ": " & line)
      let rule = MachineRule(p: parseInt(frac[0].strip), q: parseInt(frac[1].strip),
                             next: parseInt(line[arrow + 2 .. ^1].strip))
      rules.add (c, rule)

  if result.w < 1: raise newException(ValueError, "W (number of states) must be at least 1")
  if result.primes.len == 0: raise newException(ValueError, "primes must be specified")
  if result.halt < 0: raise newException(ValueError, "halt (halting state) must be specified")
  var L = 1
  for p in result.primes: L *= p
  result.states = newSeq[seq[MachineRule]](result.w)
  for (c, rule) in rules:
    if c notin 0 ..< result.w or rule.next notin 0 ..< result.w:
      raise newException(ValueError, "states must be in the range 0.." & $(result.w - 1))
    if rule.p < 0 or rule.q <= 0 or L mod rule.q != 0:
      raise newException(ValueError, "fraction " & $rule.p & "/" & $rule.q &
        " is not allowed (the denominator must divide " & $L &
        ", the product of the register primes)")
    result.states[c].add rule

proc reachableResidues(primes: seq[int], L: int): seq[bool] =
  ## values that k mod L can take (k is a product of register primes only)
  result = newSeq[bool](L)
  var frontier = @[1 mod L]
  result[1 mod L] = true
  while frontier.len > 0:
    let x = frontier.pop
    for p in primes:
      let y = x * p mod L
      if not result[y]:
        result[y] = true
        frontier.add y

proc compileMachine(mc: Machine): (int, seq[(BigInt, BigInt)]) =
  var L = 1
  for p in mc.primes: L *= p
  let M = mc.w * L
  let reachable = reachableResidues(mc.primes, L)
  var pairs = newSeq[(BigInt, BigInt)](M)
  for r in 0 ..< M:
    pairs[r] = (zero, zero)               # unused residue: n → 0 (runtime error)
    let c = r mod mc.w
    let s = (r div mc.w) mod L
    if mc.states[c].len == 0 and c != mc.halt: continue
    if not reachable[s]: continue
    if c == mc.halt and s == 1:           # k ≡ 1 (mod L) implies k = 1
      pairs[r] = (zero, M.initBigInt)     # n → 1, halt
      continue
    for rule in mc.states[c]:
      if s mod rule.q == 0:               # q | k  ⇔  q | (k mod L)
        let a = M * rule.p div rule.q
        var b = M * rule.next - a * c
        if b < 0: b = min(0, b + M - 1)
        pairs[r] = (a.initBigInt, b.initBigInt)
        break
  (M, pairs)

# ---------- execution ----------

proc floorDiv(x: BigInt, m: int): BigInt =
  let bm = m.initBigInt
  var (q, r) = divmod(x, bm)
  if r != zero and (r < zero) != (bm < zero): q = q - one
  q

proc residueChar(r: int, m: int): string =
  const digits = "0123456789abcdefghijklmnopqrstuvwxyz"
  if m <= digits.len: $digits[r] else: $r & ","

type Outcome = enum Halted, Cycled, Undecided, Crashed

proc run(prog: Program, n0: BigInt, trace, values: bool, maxSteps: int): int =
  if n0 <= zero:
    stderr.writeLine "error: the input must be a positive integer"
    return 1

  var traceBuf = ""
  proc step(n: BigInt): BigInt =
    if prog.m == 0: return n               # no rules = identity function
    let r = toInt[int](n mod prog.m.initBigInt).get
    if trace: traceBuf.add residueChar(r, prog.m)
    let rule = prog.rules[r]
    floorDiv(rule.a * n + rule.b, prog.m)

  if values: echo n0
  var
    steps = 0
    counted = 0                             # steps taken from n ≡ 0 (mod m)
    outcome: Outcome
    cycleLen = 0
    hare = n0
    tortoise = n0                           # Brent's cycle detection
    power = 1
    lam = 0
  while true:
    if hare == one: outcome = Halted; break
    if steps >= maxSteps: outcome = Undecided; break
    if prog.m > 0 and hare mod prog.m.initBigInt == zero: inc counted
    hare = step(hare)
    inc steps
    inc lam
    if values: echo hare
    if hare <= zero: outcome = Crashed; break
    if hare == one: outcome = Halted; break
    if hare == tortoise: outcome = Cycled; cycleLen = lam; break
    if power == lam:
      tortoise = hare
      power *= 2
      lam = 0

  if trace:
    stderr.writeLine "trace: ", traceBuf
    stderr.writeLine "total steps: ", steps
  case outcome
  of Halted:
    echo counted
    return 0
  of Cycled:
    stderr.writeLine "cycle detected: entered a cycle of length ", cycleLen,
                     " by step ", steps, " (contains ", tortoise, ")"
    return 2
  of Undecided:
    stderr.writeLine "undecided: reached neither 1 nor a cycle within ", maxSteps,
                     " steps (current value has ", ($hare).len, " digits)"
    return 3
  of Crashed:
    stderr.writeLine "runtime error: the value became ", hare,
                     " (≤ 0) at step ", steps
    return 1

# ---------- display ----------

proc show(prog: Program) =
  echo "m = ", prog.m
  if prog.m == 0:
    echo "(no rules: identity function)"
  for r, rule in prog.rules:
    let sign = if rule.b < zero: " - " else: " + "
    let babs = if rule.b < zero: -rule.b else: rule.b
    echo "  n ≡ ", r, ": n → ⌊(", rule.a, "·n", sign, babs, ") / ", prog.m, "⌋"

proc warnLeftover(prog: Program) =
  if prog.leftover != one:
    stderr.writeLine "warning: ignoring prime factors not used by any rule (product = ",
                     prog.leftover, ")"

# ---------- main ----------

proc usage() =
  echo """usage:
  collatz run      <program> <n> [--trace] [--values] [--max=N]
  collatz show     <program>
  collatz encode   <m> <a0> <b0> <a1> <b1> ...
  collatz fractran <p/q> <p/q> ...
  collatz compile  <file.machine>

<program> and <n> accept decimal numbers, expressions like 2^5*3^4+1,
or @file to read the number from a file."""

proc main(): int =
  let args = commandLineParams()
  if args.len == 0:
    usage(); return 1
  try:
    case args[0]
    of "run":
      var pos: seq[string]
      var trace, values = false
      var maxSteps = 1_000_000
      for a in args[1..^1]:
        if a == "--trace": trace = true
        elif a == "--values": values = true
        elif a.startsWith("--max="): maxSteps = parseInt(a[6..^1])
        else: pos.add a
      if pos.len != 2:
        usage(); return 1
      let prog = decode(parseProgramNumber(pos[0]))
      warnLeftover(prog)
      return run(prog, parseProgramNumber(pos[1]), trace, values, maxSteps)
    of "show":
      if args.len != 2:
        usage(); return 1
      let prog = decode(parseProgramNumber(args[1]))
      show(prog)
      warnLeftover(prog)
    of "encode":
      if args.len < 2:
        usage(); return 1
      let m = parseInt(args[1])
      if args.len != 2 + 2*m:
        stderr.writeLine "error: m = ", m, " requires ", m, " pairs of (a, b)"
        return 1
      var pairs: seq[(BigInt, BigInt)]
      for r in 0 ..< m:
        pairs.add (parseBig(args[2 + 2*r]), parseBig(args[3 + 2*r]))
      echo encode(m, pairs)
    of "fractran":
      if args.len < 2:
        usage(); return 1
      var fracs: seq[(int, int)]
      for f in args[1..^1]:
        let pq = f.split('/')
        if pq.len != 2: raise newException(ValueError, "cannot read fraction: " & f)
        fracs.add (parseInt(pq[0]), parseInt(pq[1]))
      echo fromFractran(fracs)
    of "compile":
      if args.len != 2:
        usage(); return 1
      let mc = parseMachine(readFile(args[1]))
      let (M, pairs) = compileMachine(mc)
      echo encode(M, pairs)
      if mc.start >= 0:
        stderr.writeLine "m = ", M, "; input is n = ", mc.w, "·k + ", mc.start,
                         " (k = product of register primes)"
    else:
      usage(); return 1
  except ValueError, IOError:
    let e = getCurrentException()
    stderr.writeLine "error: ", e.msg
    return 1

when isMainModule:
  quit main()
