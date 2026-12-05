# Code review and discussion with Claude (2026-12-05)

Transcript of a conversation with Claude (Opus 5.5, via Claude Code) about this package.
The first part (the review, prior art, efficiency and higher dimensions) is given in full. The
rest of the session, where the changes were made, is summarised more briefly; commit ids are
given so the details can be found in the git history.
Literature references were first given from memory in the conversation. Full bibliographic details,
checked against publisher and indexing records, were added afterwards in the [References](#references) section at the end.

---

## User

> Hi. This is a julia package that implements the ideas from: Duncan, Alan, and Graham Stark. [A Recursive Algorithm to Generate Piecewise Linear Budget Contraints, IFS Working Paper 2000/01 May 2, 2000] (https://doi.org/10.1920/wp.ifs.2000.0011).

## Claude

I've read through the package. The core is `src/BudgetConstraints.jl`, about 330 lines. Here's how it works:

- **`makebc(data, getnet, settings)`** is the entry point. `getnet(data, gross)` is your tax-benefit calculator.
- **`generate!`** is the recursive step from the paper. On an interval `[start, end]`, it takes the slope just inside each end. If the two lines are the same (`≈`), the interval is linear, so it keeps both endpoints. If not, it splits at the point where the two lines cross, or at the midpoint if that point falls outside the interval, and recurses on each half. `maxdepth` stops it if it goes too deep.
- **`censor`** sorts the points and drops ones that lie on a straight line between their neighbours. It can also round the output.
- **Helpers:** `annotate_bc` gives the intercept and marginal rate of each segment, `get_x_from_y` goes from net income back to gross, and `pointstoarray` converts the result for plotting.

While reading, I noticed some things you may want to fix:

1. **`≈(::Point2D, ::Point2D)` gives the opposite answer.** The code is `abs(left.x ≈ right.x) < tentol`, which takes `abs` of a Bool. It returns `true` when the points are *not* close. Nothing inside the package seems to call it, but it's exported through `Base.≈`. The FIXME next to it marks this spot.
2. **`censor` can skip the last interior point.** The loop is `while i < (nbc - 1)`, so it never tests `i = nbc-1`. A redundant point just before the end can survive. It also reads `bc[1]` before the `nbc < 3` guard, so an empty set would throw an error.
3. **`get_x_from_y` on a flat segment returns the wrong thing.** A flat segment becomes vertical after swapping x and y, and in that case the function returns `y` as the x value. Something like `bc[i-1].x` would make more sense. Separately, if the constraint has a downward jump, there can be more than one gross income for the same net, and the function just returns the first one it finds.
4. **The `Line2D` `≈` ignores your settings.** It uses the global `TOLERANCE` rather than `settings.tolerance`, as the FIXME there says.
5. **Smaller things:**
   - The module docstring cites "Stark and Duncan 1992".
   - `maxdepth::Integer` is an abstract field type.
   - `Test` is listed in `[deps]` as well as `[extras]`.
   - The README still has a Travis badge.
   - `first` and `last` in `censor` are assigned but never used.

---

## User

> Thank you: that's all useful. A few more questions: 1) is there prior art on this idea? For example in pure mathematics or computer science? 2) could it be made more efficient, for example by removing recursion; 3) could it be extended easily to 3 or more dimensions?

## Claude

### 1. Prior art

The algorithm has close relatives in several fields. I'm working from memory here, so please check these references before you cite them.

- **Sandwich algorithms for convex functions.** This is the closest match. You approximate a univariate convex function by taking the tangent lines at the two ends of an interval, evaluating at their intersection, and recursing on each side. The standard references are Burkard, Hamacher & Rote (1991), "Sandwich approximation of univariate convex functions…" (*Naval Research Logistics*), and Rote (1992) on its convergence rate. Your algorithm is essentially this without the convexity requirement. Without convexity there's no guaranteed sandwich, which is why you fall back to bisection.
- **The Eisner–Severance method and parametric optimisation.** Eisner & Severance (1976, *JACM*) find every breakpoint of a piecewise-linear concave value function this way, and it's exact. In multi-objective optimisation the same idea is the NISE method (Cohon, Church & Sheer 1979), which traces a Pareto frontier. The known result is that each linear piece costs a small, fixed number of evaluations. That matches what happens in your algorithm with a clean kink: the intersection lands exactly on it in one step.
- **Adaptive plotting and curve flattening.** Plotting software such as Mathematica's `Plot` refines its sample points recursively until the curve looks straight. In graphics, recursive subdivision flattens Bézier and spline curves the same way (e.g. Lane & Riesenfeld 1980). What your `censor` step does, removing points that lie on a straight line, is a simple form of polyline simplification (Ramer 1972; Douglas & Peucker 1973).
- **Jumps.** Locating a jump amounts to bisection or regula falsi on a discontinuity, so it takes about `log2(range/tol)` evaluations per jump. With the defaults that's roughly 24 levels.
- **Economics.** Hausman's "kinky budget constraint" labour-supply work (Hausman 1981, 1985) and Moffitt (1990) use piecewise-linear budget sets, but they usually derive them by hand from the tax rules. As far as I know, building them automatically from a black-box calculator was new in the tax-benefit microsimulation literature, where people normally just used a fixed grid.

### 2. Efficiency

Removing the recursion won't buy much. The depth is shallow (logarithmic) and function calls are cheap in Julia. Almost all the cost is in calls to `getnet`, so the gains come from making fewer of them:

- **Cache values passed between calls.** Each `generate!` call makes 4 `getnet` calls, but the child calls recompute values the parent already had: the shared split point and each child's outer endpoint. If you pass endpoint values and slopes down the recursion, each split needs only 3 new evaluations (the split point and one point either side of it). I'd expect this to remove 30–50% of the calls.
- **Use a better linearity test.** At the moment `line1 ≈ line2` compares intercepts with an absolute tolerance. Intercepts get large when the slope is steep, so this can mislead. It's more robust to check whether `p4` lies on `line1`, i.e. `|y4 - (a1 + b1*x4)| < tol`. That also avoids the hard-coded global `TOLERANCE`.
- **Handle jumps sooner.** When the end slopes are parallel (a pure step), `findintersection` returns x=0, which then falls back to the midpoint. Jumping straight to bisection in that case is clearer. Stopping on a y-tolerance as well as an x-tolerance can also cut the tail of a jump search.
- **Run halves in parallel.** The left and right halves are independent, so `Threads.@spawn` on each would work if `getnet` is thread-safe. That's worthwhile when `getnet` runs a full tax-benefit model.
- **Generic types.** `data::Dict` makes users pack everything into a Dict. Letting `data` be any type, or accepting a closure `getnet(gross)`, would be more flexible and help type stability.

Each of these could be checked by counting `getnet` calls on your test system.

### 3. Three or more dimensions

It can be done, but it isn't an easy extension. The difficulty is in the geometry:

- In 2D inputs, say net income as a function of two earners' gross incomes, kinks become **lines** and the pieces become **polygons**. A single intersection point no longer pins a kink down. You have to trace a whole curve.
- The natural generalisation is to subdivide triangles (or simplices in higher dimensions): test whether the function is affine on each one, and if not, split it, perhaps along the line where the planes fitted at its vertices intersect. This is adaptive mesh refinement. For the convex case there's a literature on higher-dimensional sandwich algorithms and outer approximation in multi-objective LP (e.g. Benson 1998; Rennen, van Dam & den Hertog 2011).
- The cost grows. A kink or jump along a curve of length L needs on the order of L/tol cells along it, compared with O(1) or O(log) per kink in 1D. Discontinuities, which are common in benefit systems, make it worse.

Two practical alternatives:

- **Slices.** Run the existing 1D algorithm along a grid or set of rays in the other dimension, e.g. one budget constraint for each value of the partner's earnings. That's cheap, reuses this package, and is often what's needed for graphs and labour-supply estimation.
- **Exact symbolic evaluation.** If you control the calculator, you could evaluate it on piecewise-affine objects instead of `Float64`. Tax rules are mostly `max`, `min`, `if` and linear arithmetic, so the exact pieces in any dimension come out directly, with no sampling.

---

## User

> thank you. In the 1st instance I'd like you just to write this transcript into docs/ in markdown. I'll try the set of immediate fixes myself.

## Claude

I've written the conversation up as markdown in `docs/claude_review_2026-12-05.md` (this file).

---

## User

> could you please add (if you can) exact references for the things you cite in 'prior art'?

## Claude

I checked each reference against publisher, DOI and catalogue records, and added author–year
citations in the prior-art section plus a full [References](#references) section at the end.
Points flagged as uncertain: that Cohon, Church & Sheer (1979) is the original NISE paper; the
co-authors listed for Hausman (1981); the page range of Hausman's 1985 Handbook chapter; and
which working-paper number was right for the Duncan and Stark paper.

---

## User

> commit the docs file

## Claude

Committed as `f88dbd8`.

---

## User

> how would you suggest fixing the error 4) above?

## Claude

`≈` is just another name for `Base.isapprox`, so define the line comparison as an `isapprox`
method with an `atol` keyword, pass `settings.tolerance` to it from `generate!`, and give
`censor` a tolerance argument that `makebc` fills in. Two further suggestions:

1. `settings.tolerance` does two jobs: it is the smallest interval of gross income that is
   subdivided, and the tolerance for comparing lines. These are different quantities, so they
   could be separate settings.
2. Comparing intercepts with an absolute tolerance is sensitive to the slope: a tiny slope
   difference on a segment far from x = 0 gives a large intercept difference. Checking whether a
   point lies on a line, with an error measured in net income, is more robust.

---

## User

> would you mind making those changes yourself?

## Claude

Done: `Base.isapprox(::Line2D, ::Line2D; atol)`, used with `settings.tolerance` in `generate!`
and `censor`, plus a test. The budget constraints for the test system were unchanged. Writing
the test showed that with three points `censor`'s loop never runs (issue 2), so the test used
four points.

---

## User

> I think the two tolers is a good idea and we can deal with the breaking change with a version bump

## Claude

Added a `line_tolerance` field to `BCSettings` (with constant `LINE_TOLERANCE`), used for all
line comparisons; `tolerance` now only controls the minimum interval width. Bumped the version
to 2.0.0. Only code using the positional `BCSettings(...)` constructor breaks; keyword
construction is unaffected. Committed as `5a034d1` (along with the user's own fixes to
`get_x_from_y`, the `Point2D` `≈` method and the `censor` guard).

---

## User

> One last thing: my documentation is pretty non-existent. Could you do a draft of something that fills it out a little, please? I'll review it.

## Claude

Drafted four pages in `docs/src/`: a home page with a quick start, a guide (writing `getnet`,
settings, reading the output, plotting, hours on the x-axis), a page on how the algorithm works,
and an API reference. Examples run at build time.

Running the examples showed redundant points in the output: near-duplicate pairs of points
either side of each kink weren't merged, because the slope between two almost identical points
is mostly floating-point noise; and the last interior point was never checked (issue 2). Also,
`annotate_bc` gives meaningless values for vertical segments (jumps), and its `marginalrate` is
only a tax rate when x is gross income.

---

## User

> I've added a check on points as well as lines to censor

## Claude

The new check compared the points either side of each point, `p(i-1)` and `p(i+1)`, but the
near-duplicates are neighbouring pairs, so it never fired. Tried two alternatives on a copy:

- **A:** compare neighbouring points instead;
- **B:** drop a point if it lies within the tolerance, measured vertically, of the straight line
  between its neighbours.

Both gave correct results on all the examples; B was recommended because its tolerance is in
net-income units and a single test handles both near-duplicates and collinear points, while
jumps are never removed.

---

## User

> B sounds right. You make an interesting point in the docs about standard line and point definitions. Could you recommend one?

## Claude

Recommended keeping the package's own `Point2D` and `Line2D`. The candidates (GeometryBasics.jl,
StaticArrays.jl, Meshes.jl) define lines by two points, whereas the algorithm needs intercept and
slope; defining `isless` and `isapprox` on another package's point type would be type piracy;
and they would add dependencies for little gain. For interoperability, a plot recipe is a better
route.

---

## User

> yes please, put B in with the tests and docs

> I like the recepies idea, though I've never really understood what it's about.

## Claude

Put B into `censor` (new `onsegment` helper), fixed the loop bound, made rounding apply to small
inputs, and added tests, including pinning down the documentation examples. The docs examples
now show only the real kinks.

**What a plot recipe is:** RecipesBase.jl is a tiny companion package to Plots.jl. With it, a
package can say how to draw one of its own types without depending on Plots. Once defined,
`plot(bc)` works for anyone who has loaded Plots:

```julia
@recipe function f(bc::AbstractVector{Point2D})
    xguide --> "Gross income"
    yguide --> "Net income"
    legend --> false
    ([p.x for p in bc], [p.y for p in bc])
end
```

`-->` sets a default that the user can still override.

---

## User

> thank you. I'd like you to add recipie. Would the Makie thing add a Makie dependency to the Scottish model? Want to avoid that - takes long enough to load as it is.

## Claude

No: a package extension (Julia 1.9+) only loads when the user loads Makie themselves. The Plots
recipe was set up the same way, as an extension on RecipesBase, so plain
`using BudgetConstraints` loads nothing extra. The `julia` compat was raised to 1.9.

---

## User

> in which case please add the Makie one as well.

> and commit everything, please.

## Claude

Added a Makie extension (`convert_arguments` for point-based plots, and `plottype` so
`plot(bc)` draws lines). Makie isn't a test dependency, since it is slow to install and
precompile; its tests are in `test/makie_tests.jl` and run only when Makie is available.
Committed everything as `a414eda`.

---

## User

> I'm making a little test package at ../bcgraphics

> loading ../BudgetConstraints after Makie causes a downgrade in OrderedCollections: ⌅ [bac558e1] ↓ OrderedCollections v2.0.3 ⇒ v1.8.2 [loaded: v2.0.3]
> can you suggest why?

## Claude

The cause was Parameters.jl, not Makie: its `Project.toml` has `OrderedCollections = "1"`, and
it hasn't had a release in years. BudgetConstraints only used it for `@with_kw` on
`BCSettings`, which Julia's built-in `Base.@kwdef` replaces.

---

## User

> scotben uses parameters heavily atm, but we might as well change it here.

## Claude

Replaced `@with_kw` with `Base.@kwdef` in the package and the test system, and removed
Parameters from `Project.toml`. The package now has no hard dependencies.

---

## User

> Sorry: I had BudgetConstraints.jl in the wrong directory: you've moved up one level!

## Claude

Everything moved with it. But `bcgraphics` had added BudgetConstraints as a git dependency
(`rev = "master"`), so it only sees committed changes; `Pkg.develop(path=...)` makes it track
the working directory instead.

---

## User

> makie works perfectly

> as does plots. Thank you

## Claude

Committed the Parameters removal (`d3958df`) and a Makie section in the guide (`26bad4b`).

---

## User

> W00/11 is right. The numbering system changed after I left IFS.

## Claude

Corrected the README citation to W00/11 and fixed its link (`4b042f5`).

---

## User

> push them please

## Claude

Pushed six commits to `origin/master`.

---

## User

> add a GitHub Actions workflow for the docs

## Claude

Added `.github/workflows/Documentation.yml`. It builds on pushes to `master`, on tags and on
pull requests, and deploys to the existing `gh-pages` branch using `GITHUB_TOKEN`. `docs/make.jl`
now uses `Remotes.GitHub` for source links and sets `devbranch="master"`.

---

## User

> also could you put this transcript in docs/ as a markdown file? It's a very good record I think.

## Claude

Added the rest of the session to this file.

---

## References

*Added after the conversation.* Bibliographic details were checked against publisher, DOI and
indexing records (Springer, Wiley/RePEc, ACM/dblp, AGU, JSTOR/Econometric Society, Wolfram).
The contents of most papers were **not** re-read, so the characterisations above are still my
summaries. Please check them against the originals before relying on them.

### Sandwich algorithms

- Burkard, R. E., H. W. Hamacher and G. Rote (1991). "Sandwich approximation of univariate convex
  functions with an application to separable convex programming." *Naval Research Logistics*
  38(6): 911–924. <https://doi.org/10.1002/nav.3800380609>.
  Some later bibliographies, including Rote (1992), give the year as 1992.
- Rote, G. (1992). "The convergence rate of the sandwich algorithm for approximating convex
  functions." *Computing* 48: 337–361. <https://doi.org/10.1007/BF02238642>.
  Compares rules for choosing the next evaluation point: interval bisection, slope bisection,
  the maximum-error rule and the chord rule. For a convex function, the largest gap between the
  chord and the two end tangents is at the point where the tangents cross. So the
  maximum-error rule seems closest to the split rule in `generate!`, but I haven't checked
  this against the paper.

### Eisner–Severance method and bi-objective analogues

- Eisner, M. J. and D. G. Severance (1976). "Mathematical techniques for efficient record
  segmentation in large shared databases." *Journal of the ACM* 23(4): 619–635.
  <https://doi.org/10.1145/321978.321982>.
  The paper is about a database problem. Its breakpoint-finding procedure for parametric
  problems is now known as the "Eisner–Severance method"; see Nemesch et al. (2025).
- Cohon, J. L., R. L. Church and D. P. Sheer (1979). "Generating multiobjective trade-offs: an
  algorithm for bicriterion problems." *Water Resources Research* 15(5): 1001–1010.
  <https://doi.org/10.1029/WR015i005p01001>.
  The search confirmed the bibliographic details but not that this paper introduces "NISE"
  (non-inferior set estimation), which is how I remember it.
- Nemesch, L., S. Ruzika, C. Thielen and A. Wittmann (2025). "A survey of exact and approximation
  algorithms for linear-parametric optimization problems." *Journal of Global Optimization*
  93(1): 299–333. <https://doi.org/10.1007/s10898-025-01512-6>; preprint at
  [arXiv:2501.11544](https://arxiv.org/abs/2501.11544).
  A recent survey. It describes the Eisner–Severance method as widely used and says the
  same strategy was developed independently in multi-objective optimisation. It gives a bound of
  between 2B−1 and 3B−2 oracle calls, where B is (I believe) the number of breakpoints.

### Higher-dimensional / outer approximation

- Benson, H. P. (1998). "An outer approximation algorithm for generating all efficient extreme
  points in the outcome set of a multiple objective linear programming problem." *Journal of
  Global Optimization* 13(1): 1–24. <https://doi.org/10.1023/A:1008215702611>.
- Rennen, G., E. R. van Dam and D. den Hertog (2011). "Enhancement of sandwich algorithms for
  approximating higher-dimensional convex Pareto sets." *INFORMS Journal on Computing* 23(4):
  493–517. <https://doi.org/10.1287/ijoc.1100.0419>. Earlier version: CentER Discussion Paper
  2009-52, Tilburg University.

### Adaptive plotting, subdivision and line simplification

- Wolfram Research. `Plot` and `MaxRecursion` documentation (Wolfram Language reference).
  <https://reference.wolfram.com/language/ref/Plot.html>,
  <https://reference.wolfram.com/language/ref/MaxRecursion.html>.
  The documentation says `Plot` adds sample points adaptively and subdivides each interval at
  most `MaxRecursion` times. It doesn't describe the exact algorithm.
- Lane, J. M. and R. F. Riesenfeld (1980). "A theoretical development for the computer generation
  and display of piecewise polynomial surfaces." *IEEE Transactions on Pattern Analysis and
  Machine Intelligence* 2(1): 35–46. <https://doi.org/10.1109/TPAMI.1980.4766968>.
  A standard reference for recursive subdivision of curves and surfaces for display. de
  Casteljau's own work was in unpublished Citroën internal reports, so it isn't cited here.
- Ramer, U. (1972). "An iterative procedure for the polygonal approximation of plane curves."
  *Computer Graphics and Image Processing* 1(3): 244–256.
  <https://doi.org/10.1016/S0146-664X(72)80017-0>.
- Douglas, D. H. and T. K. Peucker (1973). "Algorithms for the reduction of the number of points
  required to represent a digitized line or its caricature." *Cartographica* 10(2): 112–122.
  <https://doi.org/10.3138/FM57-6770-U75U-7727>.

### Economics of kinked / nonlinear budget constraints

- Hausman, J. A. (1981). "Labor supply." In H. J. Aaron and J. A. Pechman (eds.), *How Taxes
  Affect Economic Behavior*, pp. 27–72. Washington, DC: Brookings Institution.
  One catalogue record (EconBiz) also lists Boskin and Burtless with Hausman. As far as I know,
  they wrote the published comments on the chapter, not the chapter itself, so check this.
- Hausman, J. A. (1985). "The econometrics of nonlinear budget sets." *Econometrica* 53(6):
  1255–1282. <https://doi.org/10.2307/1913207>.
- Hausman, J. A. (1985). "Taxes and labor supply." In A. J. Auerbach and M. Feldstein (eds.),
  *Handbook of Public Economics*, vol. 1, pp. 213–263. Amsterdam: North-Holland.
  NBER Working Paper 1102 (1983). The page range is from memory and has not been checked.
- Moffitt, R. (1990). "The econometrics of kinked budget constraints." *Journal of Economic
  Perspectives* 4(2): 119–139. <https://doi.org/10.1257/jep.4.2.119>.

### This package

- Duncan, A. and G. Stark (2000). "A recursive algorithm to generate piecewise linear budget
  constraints." IFS Working Paper W00/11, Institute for Fiscal Studies, London.
  <https://doi.org/10.1920/wp.ifs.2000.0011>.
