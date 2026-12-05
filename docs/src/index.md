```@meta
CurrentModule = BudgetConstraints
```

# BudgetConstraints.jl

`BudgetConstraints` generates complete piecewise-linear budget constraints from a tax-benefit
calculator. A budget constraint shows the net income a unit (a person, benefit unit or
household) would have at each level of gross income, or of hours worked, wage rate, and so on.

You supply a function that calculates net income for one gross income. The package
calls it as few times as it can and returns the list of points where the budget constraint
changes slope or jumps. It finds these to a high degree of accuracy, even when the system has
large discontinuities, as real tax and benefit systems often do. The result is exact for a
piecewise-linear system, not a sampled approximation on a grid.

[Here](https://stb.virtual-worlds.scot/bc-full.html) is a live example of the algorithm in
action.

The method is described in:

> Duncan, Alan, and Graham Stark (2000). "A Recursive Algorithm to Generate Piecewise Linear
> Budget Constraints." IFS Working Paper W00/11, Institute for Fiscal Studies, London.
> [https://doi.org/10.1920/wp.ifs.2000.0011](https://doi.org/10.1920/wp.ifs.2000.0011).

## Installation

```julia
using Pkg
Pkg.add("BudgetConstraints")
```

## Quick start

A toy system with a personal allowance of 100, a 20% income tax above it, and a benefit of 80
that is withdrawn at 50p for each £1 of gross income:

```@example quick
using BudgetConstraints

function getnet( data :: Dict, gross :: Real ) :: Real
    p = data[:params]
    tax = max( 0.0, gross - p.allowance ) * p.rate
    benefit = max( 0.0, p.benefit - p.taper * gross )
    return gross - tax + benefit
end

data = Dict( :params => (allowance=100.0, rate=0.2, benefit=80.0, taper=0.5) )
bc = makebc( data, getnet, BCSettings( maxgross=500.0 ))
```

Each `Point2D` has `x` (gross) and `y` (net). The kinks are at 100, where tax starts, and
at 160, where the benefit runs out.

`annotate_bc` gives the intercept and the marginal effective tax rate of each segment:

```@example quick
annotate_bc( bc )
```

See the [Guide](@ref) for how to write `getnet`, the settings, and how to read the output.
[How it works](@ref) explains the algorithm.

## Known issues

* For a vertical segment (a jump), `annotate_bc` returns a huge `taxcredit` and a meaningless
  `marginalrate`.
* I may be misunderstanding abstract types in the declarations.
* Possibly use some definition of point, line, etc. from some standard package.
