"""
Plot recipe for budget constraints. Loaded automatically when RecipesBase is
loaded, which happens whenever Plots.jl is loaded, so that `plot( bc )` works.
BudgetConstraints itself does not depend on Plots or RecipesBase.
"""
module BudgetConstraintsRecipesBaseExt

using BudgetConstraints
using RecipesBase

@recipe function f( bc :: AbstractVector{Point2D} )
    xguide --> "Gross income"
    yguide --> "Net income"
    legend --> false
    ([p.x for p in bc], [p.y for p in bc])
end

end # module
