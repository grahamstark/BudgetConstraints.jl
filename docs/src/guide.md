```@meta
CurrentModule = BudgetConstraints
```

# Guide

## Writing `getnet`

`makebc` takes a function of the form

```julia
getnet( data :: Dict, x :: Real ) :: Real
```

It should return net income when the variable on the x-axis takes the value `x`. `data` holds
everything else the calculation needs, typically the household or person and the system
parameters. `makebc` passes it through unchanged, and doesn't look inside it.

Some things to keep in mind:

* **`x` need not be gross income.** It can be anything that drives the calculation: hours
  worked, a wage rate, a second earner's income and so on. `getnet` converts it to whatever
  the calculator needs. See [Hours on the x-axis](@ref) below.
* **`getnet` must be deterministic.** The same `x` must always give the same answer. The
  algorithm compares slopes calculated from very close points, so any randomness or
  state carried from one call to the next will confuse it.
* **Modifying `data` is fine as long as you overwrite everything each time.** The test suite,
  for example, sets `person.income` and `person.hours` from `x` inside `getnet`, then runs the
  calculator. If you do this, make sure nothing from an earlier call is left behind, and
  take a `deepcopy` first if you need the original afterwards.
* **Return the same kind of income for every `x`.** If you want the budget constraint for a
  household, return household net income every time, even if the gross income you vary
  belongs to one person.

## Settings

The calculation is controlled by a [`BCSettings`](@ref) struct. Build one with keywords; any
field you leave out takes its default:

```julia
settings = BCSettings( mingross=0.0, maxgross=1_000.0 )
bc = makebc( data, getnet, settings )
```

| Field | Default | Meaning |
|:------|:--------|:--------|
| `mingross` | `0.0` | Lowest `x` value. |
| `maxgross` | `2000.0` | Highest `x` value. |
| `increment` | `0.0001` | Step either side of each end of an interval, used to estimate the slope there. |
| `tolerance` | `0.0001` | Intervals of `x` narrower than this are not subdivided further. Sets how precisely jumps are located. |
| `line_tolerance` | `0.0001` | When deciding if an interval is linear, two lines count as the same if their intercepts and slopes are both within this. When tidying the output, a point is dropped if it is within this distance (in net income) of the straight line between its neighbours. |
| `round_output` | `true` | Round the final points to 2 decimal places. |
| `maxdepth` | `500` | The maximum recursion depth. An error is thrown if it is exceeded. |

[`DEFAULT_SETTINGS`](@ref) holds the defaults. They work well for weekly or monthly incomes
measured in pounds. Usually only `mingross` and `maxgross` need to change. Some points to bear
in mind if you do change the others:

* `increment` should be smaller than the gap between any two kinks you want to find. It
  also needs to be large enough that rounding inside the calculator, for example to
  whole pence, doesn't swamp the slope estimate.
* If the calculator rounds its results, the slopes it produces are slightly noisy, and you
  may need a larger `line_tolerance`.
* `round_output=true` assumes x and y are money amounts. Turn it off if `x` is something
  like hours, where 2 decimal places may not be enough.

!!! compat "Version 2.0"
    `line_tolerance` was added in version 2.0. Before that, lines were always compared using a
    fixed global tolerance, whatever `tolerance` was set to. Code that builds `BCSettings` with
    keywords is unaffected. Code that uses the positional constructor needs the extra
    `line_tolerance` argument after `tolerance`.

## Reading the output

[`makebc`](@ref) returns a [`BudgetConstraint`](@ref): a vector of `Point2D`s sorted
by `x`. Successive points are joined by straight lines. In particular:

* A **kink**, a change in the marginal tax rate, is a point where the slope changes.
* A **jump**, for example a benefit that is lost entirely at some hours threshold, is shown
  as two points with the same `x` and different `y`.
* The first point is at `mingross` and the last at `maxgross`.

### Annotating

[`annotate_bc`](@ref) returns one named tuple per segment, with

* `taxcredit`: the intercept of the line through the segment (net income at `x = 0` if the
  line were extended back that far), and
* `marginalrate`: `1 - slope`, the marginal effective tax rate as a fraction.

`marginalrate` is only meaningful when `x` is gross income in the same units as net income.
For vertical segments (jumps) both values are meaningless.

### Reverse lookup

[`get_x_from_y`](@ref) goes the other way: it gives the `x` that produces a given net income
`y`. The budget constraint must start at `x = 0`, and `y` must be below the last point's net
income. If net income falls at some point (a downward jump), more than one `x` may give the
same `y`; the function returns the first it finds.

```@example guide
using BudgetConstraints

function getnet( data :: Dict, gross :: Real ) :: Real
    p = data[:params]
    tax = max( 0.0, gross - p.allowance ) * p.rate
    benefit = max( 0.0, p.benefit - p.taper * gross )
    return gross - tax + benefit
end

data = Dict( :params => (allowance=100.0, rate=0.2, benefit=80.0, taper=0.5) )
bc = makebc( data, getnet, BCSettings( maxgross=500.0 ))
get_x_from_y( bc, 300.0 ) # gross income needed for a net income of 300
```

### Plotting

Budget constraints can be plotted directly with either Plots.jl or Makie. Support for each
is a
[package extension](https://pkgdocs.julialang.org/v1/creating-packages/#Conditional-loading-of-code-in-packages-(Extensions)),
loaded only when you load that plotting package yourself. BudgetConstraints does not depend
on either, and loading it without them costs nothing extra.

Because jumps are shown as two points with the same `x`, both draw them as vertical lines.

#### Plots.jl

```julia
using Plots
plot( bc )
```

The axes are labelled "Gross income" and "Net income" and there is no legend by default.
Any of these can be overridden in the usual way, e.g. `plot( bc; xguide="Hours" )`, and
`plot!( bc2 )` adds a second budget constraint to the same graph.

This works through a *plot recipe*: a short definition, using the lightweight RecipesBase.jl
package, that tells Plots how to draw a vector of `Point2D`s.

#### Makie

With CairoMakie, GLMakie or WGLMakie loaded:

```julia
using CairoMakie
lines( bc )
```

`plot( bc )` also draws lines, and any other point-based plot works too, e.g. `scatter( bc )`
to show just the points, or `lines!( ax, bc2 )` to add a second budget constraint to an
existing axis. Makie doesn't label the axes by default; set the labels through the axis:

```julia
lines( bc; axis=(xlabel="Gross income", ylabel="Net income") )
```

#### Other plotting packages

[`pointstoarray`](@ref) converts the points to an n×2 matrix, with gross income in the
first column and net income in the second.

## Hours on the x-axis

Here the x-axis is hours worked, at a wage of 10 an hour. The tax system is the same as
before, without the benefit, plus a credit of 50 for anyone working 16 hours or more:

```@example guide
function getnet_hours( data :: Dict, hours :: Real ) :: Real
    p = data[:params]
    gross = hours * data[:wage]
    tax = max( 0.0, gross - p.allowance ) * p.rate
    credit = hours >= p.min_hours ? p.credit : 0.0
    return gross - tax + credit
end

data = Dict(
    :wage => 10.0,
    :params => (allowance=100.0, rate=0.2, min_hours=16.0, credit=50.0) )
makebc( data, getnet_hours, BCSettings( maxgross=60.0 ))
```

The jump at 16 hours appears as the two points `(16.0, 148.0)` and `(16.0, 198.0)`. With
hours on the x-axis, the slope of each segment is the net hourly wage, so `marginalrate`
from `annotate_bc` doesn't mean a tax rate here.
