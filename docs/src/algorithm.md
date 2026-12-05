# How it works

This is a brief outline. See Duncan and Stark (2000) for the full description.

## The problem

Most tax and benefit systems are piecewise linear in gross income. Each rate, threshold,
allowance and taper adds a kink, and benefits that start or stop at a threshold add jumps. A
budget constraint is fully described by its kinks and jumps, but they are seldom known in
advance. Rules interact, and a real household may face dozens of them at once.

The obvious approach is to evaluate the system on a fine grid of gross incomes. This is
expensive, and it still only locates each kink to within the grid spacing. It can also miss
features narrower than the grid.

## The recursive algorithm

`makebc` treats the calculator `getnet` as a black box, and works on an interval
`[start, end]`, which is initially `[mingross, maxgross]`:

1. **Estimate the slope at each end.** Evaluate `getnet` at `start` and
   `start + increment`, and at `end - increment` and `end`. This gives two short lines, one
   just inside each end of the interval.
2. **Check whether the interval is linear.** If the two lines are the same (to within
   `line_tolerance`), the budget constraint is a single straight line across the interval.
   Record both ends and stop.
3. **Otherwise, split.** Extend the two lines until they meet. If there is just one kink in
   the interval, they meet exactly at it. Split the interval at that point, or at the
   midpoint if the lines meet outside the interval, and apply the same procedure to each
   half.
4. **Stop** when an interval is narrower than `tolerance`. This is where jumps end up: a
   jump keeps being split until the interval around it is tiny.

After the recursion, `censor` sorts the points and removes any point that lies within
`line_tolerance` of the straight line between its neighbours. This removes points in the
middle of straight stretches, and the near-duplicate points the recursion leaves either
side of each kink. The two points that make up a jump are always kept. Finally, the points
are optionally rounded to 2 decimal places.

## Cost

* A single kink is usually found exactly in one step. Both halves are then linear, and the
  recursion stops after a fixed number of evaluations.
* A jump is located by repeated splitting, which takes about `log2(range / tolerance)`
  steps. With the defaults this is roughly 24.
* Values already calculated are passed down the recursion rather than recalculated. The
  first interval needs 4 evaluations; after that, each split needs at most 3 (at the split
  point and `increment` either side of it), and fewer if one half is already narrower than
  `tolerance`. Typically the total is a few dozen to a hundred or so evaluations, compared with
  thousands for a fine grid. In the package's own test system, a budget constraint with 8
  points and a jump took 100 evaluations (256 before version 2.0.1, which added this).

## Limitations

* The algorithm assumes the system is piecewise linear in `x`. Smooth curves, for example from
  a calculation that is non-linear in `x`, are approximated, possibly at the cost of many
  extra evaluations, up to `maxdepth`.
* Two kinks closer together than about `increment` may not be told apart.
* A feature that begins and ends within a single linear-looking interval, without changing
  the slopes at its ends, can be missed. A small "blip" in a benefit, for example, could be
  missed if it lies wholly between two evaluated points and the slopes either side are
  the same.
* Only one x-variable is supported. For two dimensions, for example two earners in a couple,
  the usual approach is to compute one budget constraint for each of a range of values of
  the other variable.
