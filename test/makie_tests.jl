#
# Tests for the Makie extension. Makie is slow to install and precompile, so it isn't
# a test dependency; runtests.jl only includes this file if Makie can be loaded.
# To run these, use an environment with both BudgetConstraints and Makie, e.g.
#
#    julia -e 'using Pkg; Pkg.activate(temp=true); Pkg.develop(path="."); Pkg.add(["Makie","Test"]); include("test/makie_tests.jl")'
#
using BudgetConstraints, Makie, Test

@testset "Makie extension" begin
    @test Base.get_extension( BudgetConstraints, :BudgetConstraintsMakieExt ) !== nothing
    bc = [Point2D(0.0,80.0), Point2D(100.0,130.0), Point2D(160.0,148.0), Point2D(160.0,200.0), Point2D(500.0,420.0)]
    @test Makie.plottype( bc ) == Makie.Lines
    conv = Makie.convert_arguments( Makie.Lines, bc )
    pts = conv[1]
    @test length( pts ) == 5
    @test [p[1] for p in pts] ≈ [0.0,100.0,160.0,160.0,500.0]
    @test [p[2] for p in pts] ≈ [80.0,130.0,148.0,200.0,420.0]
    # a scatter works too
    @test length( Makie.convert_arguments( Makie.Scatter, bc )[1] ) == 5
end
