using BudgetConstraints

using Test

include("mini_tb_sys.jl")


# @test size( ps ) == 4
function test_getnet( data :: Dict, gross :: Float64 ) :: Float64
     person = data[:person]
     person.income = gross
     person.hours = gross/person.wage
     rc = calculate( person, data[:params] )
     return rc[:netincome]
end


function make_one_bc( person :: Person, params :: MiniParams ) :: BudgetConstraint
    data = Dict(
        :person=>person,
        :params=>params )
    bc = BudgetConstraints.makebc( data, test_getnet )
    return bc

end

@testset "reverse lookup thing" begin
    x1 = Point2D(0,10) # 100%
    x2 = Point2D(10,10) # 100%
    x3 = Point2D(20,20)  # 0%
    x4 = Point2D(40,30)  # 50%
    x5 = Point2D(100,45) # 75%
    bc = [x1,x2,x3,x4,x5]
    yn = get_x_from_y(bc,0.0) # some abitrary number between 0 and 10
    @test 0.0 >= yn <= 10.0

    yn = get_x_from_y(bc,11.0) # 0 mr so gross=net
    @test yn ≈ 11.0

    yn = get_x_from_y(bc,21.0) # 50% mr so 20 + 2
    @test yn ≈ 22.0

    yn = get_x_from_y(bc,31.0) # 75% mr so 40 + 4
    @test yn ≈ 44.0

end

@testset "BudgetConstraints.jl" begin

    using Test

    # @testset begin
     p1 = Point2D( 1.011,2.011)
     p2 = Point2D( 1.011, 2.011 )
     p3 = Point2D( 1.011, 3.011 )
     p4 = Point2D( -1.011, -3.011 )
     p5 = Point2D( 10.011, 13.011 )

     bc = BudgetConstraint( [p1,p2,p3,p4,p5])

    sort!( bc )

    @test size( bc )[1] == 5

    ps = Set([p1,p2,p3,p4,p5] )
    push!( ps, p1 )
    push!( ps, p2 )
    push!( ps, p3 )
    push!( ps, p4 )
    push!( ps, p5 )
    println( "ps = $ps ")
    push!( ps, Point2D( 1.0011, 1.999999 ))

    bc2 = censor( ps )

    println( "bc2 = $bc2 ")
    @test size( bc2 )[1] == 5
    pers = Person()
    pars = deepcopy(MiniParams())
    res = calculate( pers, pars )
    println( "res=$res" )


    bc = make_one_bc( Person(), MiniParams() )
    println( "\nDefault Case\n")
    println(BudgetConstraints.pointstoarray( bc))
    annotations = annotate_bc( bc )
    println( annotations )


    bc = make_one_bc( Person(), ZERO_PARAMS )
    println( "\nZero Params\n")
    println( BudgetConstraints.pointstoarray( bc))
    annotations = annotate_bc( bc )
    println( annotations )

    person = deepcopy(Person())
    # rc = calculate( Person(), pars )
    pars999 = MiniParams()
    pars999.it_allow = 999.0

    println( "\n999 allowance case\n")
    bc = make_one_bc( person, pars999 )
    println( BudgetConstraints.pointstoarray( bc ))
    annotations = annotate_bc( bc )
    println( annotations )



end

@testset "line_tolerance setting is respected" begin
    l1 = BudgetConstraints.Line2D( 10.0, 0.5 )
    l2 = BudgetConstraints.Line2D( 10.05, 0.5 )
    @test !( l1 ≈ l2 ) # default LINE_TOLERANCE
    @test isapprox( l1, l2; atol=0.1 )
    @test !isapprox( l1, l2; atol=0.01 )

    # censor: 2nd point is 0.02 above the 45 degree line, so it is only
    # dropped with a looser tolerance; the 3rd point then goes too.
    ps = Set([Point2D(0.0,0.0), Point2D(10.0,10.02), Point2D(20.0,20.0), Point2D(30.0,30.0)])
    @test size( censor( ps, false ))[1] == 4
    @test size( censor( ps, false, 0.1 ))[1] == 2

    # makebc: default settings should match passing the default tolerances explicitly
    data = Dict( :person=>Person(), :params=>MiniParams() )
    bcdef = makebc( data, test_getnet )
    bcexp = makebc( data, test_getnet, BCSettings(
        tolerance=BudgetConstraints.TOLERANCE,
        line_tolerance=BudgetConstraints.LINE_TOLERANCE ))
    @test bcdef == bcexp
    @test DEFAULT_SETTINGS == BCSettings()
    # much looser tolerances should never give more points
    bcloose = makebc( data, test_getnet, BCSettings( line_tolerance=0.01 ))
    @test size( bcloose )[1] <= size( bcdef )[1]
    bcloose = makebc( data, test_getnet, BCSettings( tolerance=0.01 ))
    @test size( bcloose )[1] <= size( bcdef )[1]
end

# two toy systems also used in the documentation
function getnet_simple( data :: Dict, gross :: Real ) :: Real
    p = data[:params]
    tax = max( 0.0, gross - p.allowance ) * p.rate
    benefit = max( 0.0, p.benefit - p.taper * gross )
    return gross - tax + benefit
end

function getnet_hours( data :: Dict, hours :: Real ) :: Real
    p = data[:params]
    gross = hours * data[:wage]
    tax = max( 0.0, gross - p.allowance ) * p.rate
    credit = hours >= p.min_hours ? p.credit : 0.0
    return gross - tax + credit
end

@testset "censor removes redundant points" begin
    # 3 collinear points: the middle one goes (the old loop never checked it)
    ps = Set([Point2D(0.0,0.0), Point2D(10.0,5.0), Point2D(20.0,10.0)])
    @test censor( ps ) == [Point2D(0.0,0.0), Point2D(20.0,10.0)]

    # a genuine kink is kept
    ps = Set([Point2D(0.0,0.0), Point2D(10.0,10.0), Point2D(20.0,15.0)])
    @test length( censor( ps )) == 3

    # a jump (two points with the same x) is kept
    ps = Set([Point2D(0.0,0.0), Point2D(10.0,10.0), Point2D(10.0,20.0), Point2D(20.0,30.0)])
    @test censor( ps ) == [Point2D(0.0,0.0), Point2D(10.0,10.0), Point2D(10.0,20.0), Point2D(20.0,30.0)]

    # near-duplicate points either side of a kink are merged
    ps = Set([Point2D(0.0,0.0), Point2D(9.99999999,9.99999999), Point2D(10.00009999,10.00004999),
              Point2D(15.00000001,12.500000005), Point2D(15.00000003,12.500000015), Point2D(20.0,15.0)])
    @test censor( ps ) == [Point2D(0.0,0.0), Point2D(10.0,10.0), Point2D(20.0,15.0)]

    # small inputs
    @test censor( BudgetConstraints.PointsSet() ) == Point2D[]
    @test censor( Set([Point2D(1.234,5.678)]) ) == [Point2D(1.23,5.68)]
end

@testset "documentation examples" begin
    data = Dict( :params => (allowance=100.0, rate=0.2, benefit=80.0, taper=0.5) )
    bc = makebc( data, getnet_simple, BCSettings( maxgross=500.0 ))
    @test bc == [Point2D(0.0,80.0), Point2D(100.0,130.0), Point2D(160.0,148.0), Point2D(500.0,420.0)]
    @test get_x_from_y( bc, 300.0 ) ≈ 350.0

    data = Dict( :wage => 10.0,
        :params => (allowance=100.0, rate=0.2, min_hours=16.0, credit=50.0) )
    bc = makebc( data, getnet_hours, BCSettings( maxgross=60.0 ))
    @test bc == [Point2D(0.0,0.0), Point2D(10.0,100.0), Point2D(16.0,148.0),
                 Point2D(16.0,198.0), Point2D(60.0,550.0)]
end

@testset "plot recipe" begin
    # without RecipesBase loaded the extension isn't present; loading it
    # (as Plots.jl does) activates the recipe.
    @eval using RecipesBase
    @test Base.get_extension( BudgetConstraints, :BudgetConstraintsRecipesBaseExt ) !== nothing
    bc = [Point2D(0.0,80.0), Point2D(100.0,130.0), Point2D(160.0,148.0), Point2D(500.0,420.0)]
    rd = RecipesBase.apply_recipe( Dict{Symbol,Any}(), bc )
    @test length( rd ) == 1
    @test rd[1].args == ([0.0,100.0,160.0,500.0], [80.0,130.0,148.0,420.0])
    @test rd[1].plotattributes[:xguide] == "Gross income"
    @test rd[1].plotattributes[:yguide] == "Net income"
    # user settings override the defaults
    rd = RecipesBase.apply_recipe( Dict{Symbol,Any}( :xguide=>"Hours" ), bc )
    @test rd[1].plotattributes[:xguide] == "Hours"
end

@testset "getnet call counts" begin
    # values are passed down the recursion, not recalculated; these were
    # 56 and 160 calls before that was added (version 2.0.1), with identical results.
    ncalls = Ref(0)
    counted_simple( data, gross ) = ( ncalls[] += 1; getnet_simple( data, gross ))
    counted_hours( data, hours ) = ( ncalls[] += 1; getnet_hours( data, hours ))

    data = Dict( :params => (allowance=100.0, rate=0.2, benefit=80.0, taper=0.5) )
    bc = makebc( data, counted_simple, BCSettings( maxgross=500.0 ))
    @test bc == [Point2D(0.0,80.0), Point2D(100.0,130.0), Point2D(160.0,148.0), Point2D(500.0,420.0)]
    @test ncalls[] <= 25

    ncalls[] = 0
    data = Dict( :wage => 10.0,
        :params => (allowance=100.0, rate=0.2, min_hours=16.0, credit=50.0) )
    bc = makebc( data, counted_hours, BCSettings( maxgross=60.0 ))
    @test length( bc ) == 5
    @test ncalls[] <= 63
end

# Makie extension tests: only if Makie is available (it isn't a test dependency).
if Base.find_package( "Makie" ) !== nothing
    include( "makie_tests.jl" )
else
    @info "Makie not available: skipping Makie extension tests (see test/makie_tests.jl)"
end
