"""
Makie support for budget constraints. Loaded automatically when Makie is loaded
(e.g. via CairoMakie or GLMakie), so that `lines( bc )`, and plain `plot( bc )`,
work. BudgetConstraints itself does not depend on Makie.
"""
module BudgetConstraintsMakieExt

using BudgetConstraints
using Makie

# A budget constraint converts to x and y vectors for any point-based plot
# (lines, scatter, stairs, ...).
function Makie.convert_arguments( P :: Makie.PointBased, bc :: AbstractVector{BudgetConstraints.Point2D} )
    return Makie.convert_arguments( P, [p.x for p in bc], [p.y for p in bc] )
end

# Plain `plot( bc )` draws lines, not the Makie default of scatter.
Makie.plottype( :: AbstractVector{BudgetConstraints.Point2D} ) = Makie.Lines

end # module
