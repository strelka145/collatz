# Generalized Collatz Language

**A program is a single positive integer. Running it means repeatedly applying the Collatz-style function that integer encodes.**

This is an esoteric programming language that takes the Collatz rule ("halve it if even, triple it and add one if odd"), generalizes it, and uses it directly as a model of computation. The original Collatz function is itself a program in this language: its number is `20669988108`.

---

## Contents

1. [The Core Idea](#1-the-core-idea)
2. [Execution Model](#2-execution-model)
3. [Program Encoding](#3-program-encoding)
4. [Halting, Output, and Errors](#4-halting-output-and-errors)
5. [Sample Programs](#5-sample-programs)
6. [Programming Techniques](#6-programming-techniques)
7. [Relationship to FRACTRAN](#7-relationship-to-fractran)
8. [Computational Power and the Halting Problem](#8-computational-power-and-the-halting-problem)
9. [Using the Interpreter](#9-using-the-interpreter)
10. [Specification Summary](#10-specification-summary)

---

## 1. The Core Idea

| | In this language |
|---|---|
| State | A single positive integer `n` |
| One step | Choose a rule by `n mod m`, then transform `n` |
| Halting | Stop when `n` reaches 1 |
| Output | The number of steps taken while `n` was divisible by `m` |

The Collatz conjecture asks: "Does every starting number eventually reach 1?" In this language, the same question becomes: **"Does program 20669988108 halt on every input?"**

---

## 2. Execution Model

A program is a **rule table**: a modulus `m` and a pair of coefficients `(a_r, b_r)` for each residue `r = 0, 1, …, m−1`.

If the current value is `n`, one step is:

```
r = n mod m
n ← ⌊(a_r · n + b_r) / m⌋
```

- `a_r` is a non-negative integer, and `b_r` is any integer (it may be negative).
- Division **rounds down**. Rules never have to be written so that the result divides evenly, so **every positive integer is a valid program**.

### Example: the original Collatz function

With `m = 2`:

| Residue r | a_r | b_r | Rule | Meaning |
|---|---|---|---|---|
| 0 (even) | 1 | 0 | ⌊(1·n + 0) / 2⌋ | n/2 |
| 1 (odd) | 6 | 2 | ⌊(6·n + 2) / 2⌋ | 3n + 1 |

Writing every rule in this one form means any rule table can be handled by the same formula.

![How one step works](docs/one_step.gif)

This is the original Collatz function running on input 7. It walks through two steps in detail (choose a row of the rule table by the residue, evaluate the formula, get the next n), then fast-forwards to 1.

---

## 3. Program Encoding

The rule table is packed into a single integer using prime factorization:

```
P = 2^m × 3^a₀ × 5^z(b₀) × 7^a₁ × 11^z(b₁) × 13^a₂ × 17^z(b₂) × …
```

- The **exponent of 2** is the modulus `m`.
- The primes after 2 come in pairs, one pair per residue `r`:
  - the exponent of the `(2r+2)`-th prime is `a_r`
  - the exponent of the `(2r+3)`-th prime is `z(b_r)`
- `z` is **zigzag encoding**, which lets negative numbers become exponents (non-negative integers):

| b | 0 | −1 | 1 | −2 | 2 | −3 | 3 | … |
|---|---|---|---|---|---|---|---|---|
| z(b) | 0 | 1 | 2 | 3 | 4 | 5 | 6 | … |

### Example: the number of the original Collatz function

`m = 2`, `(a₀, b₀) = (1, 0)`, `(a₁, b₁) = (6, 2)`, so

```
P = 2² × 3¹ × 5⁰ × 7⁶ × 11⁴ = 20669988108
```

### Why decoding is easy

To decode, just divide out each small prime as many times as possible, in increasing order. There is never a need to factor out a large prime. And since a prime with exponent 0 doesn't change the product, **unused rules add no digits at all to the program number**.

### Edge cases

- **P is odd (m = 0)**: a program with no rules. It is treated as the identity function `n → n`.
- **Unused prime factors**: if P contains primes beyond the `(2m+1)`-th, they are ignored (the interpreter prints a warning).

---

## 4. Halting, Output, and Errors

### Halting

A run stops as soon as `n = 1`. If the input is already 1, it stops after 0 steps.

### Output: counted steps

The output is **the number of steps taken from a state where `n ≡ 0 (mod m)`**. These are called counted steps.

The output is deliberately not the total number of steps, because that would mix all of the computation's work into the answer:

- Any input other than 1 takes at least one step, so an answer of 0 would be impossible.
- Functions with small answers but heavy computation (such as primality testing) could not be written.

With counted steps, steps from a nonzero residue count as "work" and are left out, so **the work and the answer are kept separate**.

### Four possible outcomes

| Outcome | Meaning | Exit code |
|---|---|---|
| Halted | Reached 1; prints the number of counted steps | 0 |
| Cycle | Entered a cycle that does not contain 1 | 2 |
| Undecided | Reached neither 1 nor a cycle within the step limit | 3 |
| Error | The value became ≤ 0, etc. | 1 |

The two ways of not halting, cycling and diverging, are exactly the two kinds of counterexample considered for the Collatz conjecture. Cycles can be detected, but **divergence can never be confirmed by running the program**. All the interpreter can do is report "not known yet".

---

## 5. Sample Programs

### 5.1 Original Collatz: number of halvings

```
Program: 20669988108
Input:   n
Output:  the number of times n is halved before reaching 1
```

- Input `27` gives `70` (111 total steps, 41 of which are 3n+1).
- Input `2^10` gives `10`. On powers of 2, this is **a program that computes log₂**.

### 5.2 Addition

```
Program: 9656070360756559626008173557560788733493312
Input:   2^(x+1) × 3^y
Output:  x + y
```

The rule table has `m = 6` and does the following:

- if divisible by 3, divide by 3
- otherwise, if even, trade one 2 for a 3 (× 3/2)

Trajectory for `2 + 3` (input 2³·3³ = 216):

```
n:       216 → 72 → 24 → 8 → 12 → 4 → 6 → 2 → 3 → 1
n mod 6:   0    0    0   2    0   4   0   2   3
```

There are five steps from residue 0, so the output is `5` (out of 9 total steps).

The extra 2 in the input acts as a **pen**. As long as at least one 2 is present when a 3 is removed, n is divisible by 6 and the step is counted. The last remaining pen is cleaned up as 2 → 3 → 1 without being counted.

![The addition program](docs/addition.gif)

### 5.3 Multiplication

```
Program: multiply_program.txt (about 85,000 digits)
Input:   2^(x+2) × 3^y + 1
Output:  x × y
```

```sh
./collatz run @multiply_program.txt "4*2^7*3^6+1"    # 7 × 6 → 42
```

This uses `m = 120` and the "low digits as control state" technique described below (→ [6.3](#63-low-digits-as-control-state)). Verified on cases such as 7×6 = 42 and 12×9 = 108.

![The multiplication program](docs/multiplication.gif)

This is 2 × 3. Each time one y moves into scratch, one cell of the grid fills in; repeating this x times builds an x × y rectangle. The run takes 23 steps in total, but only 6 of them are counted.

### 5.4 Programs that don't halt

| Program | Rule | Behavior |
|---|---|---|
| `1879089828` | n/2 if even, 3n − 1 if odd | Input 5 loops 5 → 14 → 7 → 20 → 10 → 5 (exit code 2) |
| `49628641447308` | n/2 if even, 5n + 1 if odd | Input 7 keeps growing; 70 digits after 2000 steps. Undecided (exit code 3) |

---

## 6. Programming Techniques

### 6.1 Prime factors as registers

If the input is written as `2^x × 3^y`, each prime's exponent works as a register (variable):

- "divide n by 2" = decrement register x
- "multiply n by 3" = increment register y
- "is n divisible by 2?" = is x nonzero?

If `m` is the product of the primes in use, the residue `n mod m` alone tells you which registers are empty.

### 6.2 Pens: creating the moment to count

A step is counted only when `n` is divisible by `m`. So by temporarily placing the missing prime factors just before the step you want to count, you can count exactly the steps you choose. The extra 2 in addition and the 5 placed in the scratch register in multiplication are pens.

### 6.3 Low digits as control state

Representing states (a program counter) with primes makes `m` the product of every prime used, so it grows rapidly with each prime added. Instead, read n like this:

```
n = W·k + c      c = n mod W (control state),  k = data (prime factors are registers)
```

With modulus `M = W × L` (where L is the product of the register primes), one look at `n mod M` gives both the state c and which primes divide k.

A rule that multiplies the data by a fraction p/q in state c and moves to state c' is built as:

```
a = M·p/q
b = M·c' − a·c
```

This gives `n → W·(k·p/q) + c'`. Here **+b becomes essential**, because multiplication alone cannot rewrite the low digit c.

#### Inside the multiplication program (W = 4, L = 30, M = 120)

Registers: 2 = x, 3 = y, 5 = scratch.

| State c | Action |
|---|---|
| 1 (start) | If x ≥ 1, place a pen in scratch and go to state 0. If x = 0, go to state 3 |
| **0** | Move one y into scratch (**counted**). If y is empty, remove the pen and go to state 2 |
| 2 | Move all of scratch back into y. When done, decrement x and go to state 1 |
| 3 (cleanup) | Discard y. When k = 1, send n → 1 and halt |

A step is counted only "in state 0 while k is divisible by 30". In state 0, x ≥ 1 and the pen are always present, so each y moved is counted once. This repeats x times, so the output is x·y. The `+1` in the input means "start in state 1".

Residues that match no state are set to `a = b = 0` (they immediately become 0 and error). Their exponents are 0, so they add no digits to the program number.

### 6.4 The compiler (`collatz compile`)

Write a "FRACTRAN with states" program like the table above in a `.machine` file, and `collatz compile` turns it into a program number. The multiplication program is in `multiply.machine`.

```sh
./collatz compile multiply.machine > multiply_program.txt
# prints "m = 120; input is n = 4·k + 1 (k = product of register primes)" to stderr
```

#### Writing a `.machine` file

```
W 4             # number of states (n mod W is the state)
primes 2 3 5    # primes used as registers
start 1         # initial state (only used to describe the input form; optional)
halt 3          # in this state, k = 1 sends n → 1 and halts

# state: fraction -> next state
0: 5/3  -> 0
0: 1/5  -> 2
1: 10/2 -> 0    # unreduced: "if divisible by 2, multiply by 5"
1: 1/1  -> 3
...
```

- Rules for the same state are tried **from top to bottom**. The first one whose denominator divides k is used.
- A fraction `p/q` means "if k is divisible by q, multiply k by p/q". Writing it unreduced, like `10/2`, lets you set the divisibility condition (2) and the multiplier (×5) separately.
- Denominators must divide the product of `primes`. Any other denominator is an error.
- Everything from `#` to the end of the line is a comment.
- Only rules applied in state 0 while k is divisible by the product of primes produce counted steps.
- Residues that match no rule become `a = b = 0` (they immediately become 0 and error). They add no digits to the program number.

---

## 7. Relationship to FRACTRAN

[FRACTRAN](https://esolangs.org/wiki/Fractran) is a language invented by Conway in which a program is a list of fractions.

| | FRACTRAN | This language |
|---|---|---|
| Program | A list of fractions | A single integer |
| Choosing a rule | The first fraction in the list that gives an integer | Determined by `n mod m` |
| One step | n → n·p/q (multiplication only) | n → ⌊(a·n + b)/m⌋ (with addition) |
| Halting | No fraction gives an integer | n = 1 |
| Output | n at halt | Number of counted steps |

### FRACTRAN is a special case of this language

If the modulus is L, the lcm of the denominators, then "is n divisible by denominator q?" is the same question as "is n mod L divisible by q?". So **which fraction applies first is fixed in advance for each residue**, and a FRACTRAN program converts as:

```
if p/q is the first fraction that applies for residue r,   a_r = p·L/q,  b_r = 0
```

The interpreter's `fractran` command does this conversion. The addition program is the FRACTRAN program `[1/3, 3/2]` converted this way.

### The essential difference is +b

FRACTRAN only multiplies, so its state can always be read as "prime exponents = registers". In this language, +b allows **operations that break the prime structure**, like 3n+1, and a different view, `n mod m` (the low digits in base m), comes into play.

- FRACTRAN: closed within the world of prime factors
- This language: spans the world of prime factors and the world of digits

This mixing of two structures is also exactly what makes the Collatz conjecture hard.

---

## 8. Computational Power and the Halting Problem

### Turing completeness

FRACTRAN can simulate Minsky machines (counter machines), which are Turing-complete. This language reproduces each FRACTRAN step in one step, and the remaining differences can be absorbed as follows:

- **Different halting condition**: clear every register before stopping, so that the run arrives at n = 1
- **Different output**: use pens (6.2) so that only the steps meant as the answer are counted

So this language is Turing-complete as well.

### The halting problem

"Does this program reach 1 on this input?" is undecidable in general. Conway showed in 1972 that questions of this kind are undecidable for generalized Collatz functions. Moreover, "does it reach 1 on **every** input?" is known to be strictly harder than the ordinary halting problem (a result due to Kurtz and Simon).

### Where the Collatz conjecture fits

In this language's terms, the Collatz conjecture is a question about **a single program number**: "Does program 20669988108 halt on every input?"

- For any individual input, running the program confirms that it halts. Computers have checked that there are no counterexamples up to very large numbers.
- "Every input" is infinitely many claims, so running the program can never settle it; a proof is needed.
- In principle, it could also be "true but unprovable in our current axioms".
- Even if it is proved, that settles only the halting of this one program. The halting problem for the language as a whole remains undecidable.

---

## 9. Using the Interpreter

### Building

You need Nim and the arbitrary-precision integer library `bigints`.

```sh
nimble build -d:release
```

`collatz.nimble` lists the dependency (`bigints`), so missing libraries are installed automatically. Without nimble:

```sh
nimble install bigints
nim c -d:release collatz.nim
```

### Commands

```sh
# Run (prints the number of counted steps)
./collatz run <program> <n> [--trace] [--values] [--max=N]

# Show the rule table
./collatz show <program>

# Rule table → program number
./collatz encode <m> <a0> <b0> <a1> <b1> ...

# FRACTRAN fraction list → program number (unreduced fractions like 210/5 are allowed)
./collatz fractran <p/q> <p/q> ...

# FRACTRAN with states (.machine file) → program number (→ 6.4)
./collatz compile <file.machine>
```

- `<program>` and `<n>` can be written in decimal or as expressions such as `2^2*3*7^6*11^4` or `2^5*3^4+1`.
- Prefix a path with `@` to read the number from a file (e.g. `@multiply_program.txt`). Huge numbers like the multiplication program exceed the Windows command-line limit (32,767 characters), so use this form for them.
- `--trace`: print the sequence of residues and the total number of steps.
- `--values`: print n at every step.
- `--max=N`: step limit (default 1,000,000).

### Examples

```sh
$ ./collatz show 20669988108
m = 2
  n ≡ 0: n → ⌊(1·n + 0) / 2⌋
  n ≡ 1: n → ⌊(6·n + 2) / 2⌋

$ ./collatz run 20669988108 27
70

$ ./collatz run 9656070360756559626008173557560788733493312 "2^3*3^3" --trace
trace: 000204023
total steps: 9
5

$ ./collatz run 1879089828 5
cycle detected: entered a cycle of length 5 by step 12 (contains 7)
```

### Implementation notes

- **Decoding**: divide out 2 as many times as possible to get m, then divide by the following primes in turn to read `a_r` and `z(b_r)`.
- **Cycle detection**: uses Brent's algorithm. It doesn't store the trajectory, so memory stays small even when the values get huge.
- **Speed**: for programs with large numbers (such as the ~85,000-digit multiplication program), almost all of the run time goes into decoding (about 1 second on our test machine).

---

## 10. Specification Summary

| Item | Specification |
|---|---|
| Program | A positive integer P |
| Encoding | P = 2^m × ∏ p_{2r+2}^{a_r} × p_{2r+3}^{z(b_r)} (p_i is the i-th prime) |
| State | A positive integer n (initial value = input) |
| Step | r = n mod m, n ← ⌊(a_r·n + b_r)/m⌋ |
| m = 0 | Treated as the identity function |
| Halting | n = 1 |
| Output | Number of steps taken from n ≡ 0 (mod m) |
| Errors | n becomes ≤ 0, or the input is not positive |
| Extra prime factors | Ignored |
