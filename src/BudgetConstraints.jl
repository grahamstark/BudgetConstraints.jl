module BudgetConstraints


export BCSettings, BudgetConstraint, annotate_bc, pointstoarray
export makebc,Point2D, censor, pointstoarray, DEFAULT_SETTINGS
export get_x_from_y

"""
A piecewise_linear_generator. Used for generating budget constraints used in
conventional microeconomics. See Stark and Duncan 1992.
"""

"""
A point; in our case y is net income (or something) and x gross.
"""
struct Point2DG{T<:Real}
      x::T
      y::T
end

const Point2D = Point2DG{Float64}

"""
a line between 2 points; used internally
"""
struct Line2DG{T<:Real}
      a::T
      b::T
end

const Line2D = Line2DG{Float64}

"""
A budget constraint is then just an ordered list
of points.
"""
const BudgetConstraint = AbstractArray{Point2D,1}

const PointsSet = Set{Point2D}

const VERTICAL   = 9_999_999_999.9999;
const TOLERANCE  = 0.0001;
const LINE_TOLERANCE = 0.0001;
const INCREMENT  = 0.0001;
const MAX_DEPTH  = 500;
const MAX_INCOME = 2_000.0;
const MIN_INCOME = 0.0;

const ROUND_OUTPUT = false;

"""
settings for the calclation. Calculate over
`mingross` to `maxgross`.

* `increment`: the step either side of each end of an interval used to estimate the slope there;
* `tolerance`: stop subdividing once an interval of gross income is narrower than this;
* `line_tolerance`: when deciding if an interval is linear, two lines are treated as the
  same if their intercepts and slopes are both within this of each other. In `censor`, a
  point is dropped if it lies within this distance (in net income) of the straight line
  between its neighbours.
"""
Base.@kwdef struct BCSettings
    mingross :: Float64 = 0.0
    maxgross :: Float64 = MAX_INCOME
    increment :: Float64 = INCREMENT
    tolerance :: Float64 = TOLERANCE
    line_tolerance :: Float64 = LINE_TOLERANCE
    round_output :: Bool = true
    maxdepth :: Integer  = MAX_DEPTH
end

"""
The tolerances here generally work quite well.
"""
const DEFAULT_SETTINGS = BCSettings( MIN_INCOME, MAX_INCOME, INCREMENT, TOLERANCE, LINE_TOLERANCE, true, MAX_DEPTH )


function makeline( point_1 :: Point2D, point_2 :: Point2D )::Line2D
    a :: Float64 = 0.0
    b :: Float64 = 0.0
    if point_1.x == point_2.x # ?? never taken??
        b = point_1.x;
        a = VERTICAL;
    else
        b = (point_1.y - point_2.y)/(point_1.x - point_2.x );
        b = min( b, VERTICAL );
        a = ( point_1.y - point_1.x*b );
    end
    return Line2D( a, b );
end

"""
A reverse lookup. E.g given some net income `y`
what would the corresponding gross `x` have to have
been?
"""
function get_x_from_y( bc :: BudgetConstraint, y :: Real ) :: Real
    n = size(bc)[1]
    ny = -99.0
    @assert y < bc[n].y "you've given a y value > the top y in the bc of $(bc[n].y)"
    @assert bc[1].x == 0.0 "should start with zero x"
    for i in 2:n
        if bc[i].y >= y
            rb1 = Point2D( bc[i-1].y, bc[i-1].x ) # swap
            rb2 = Point2D( bc[i].y, bc[i].x ) # swap
            l = BudgetConstraints.makeline(rb1,rb2)
            if l.a ≈ VERTICAL
                # any point will do
                return bc[i-1].x
            else
                d = y-bc[i-1].y
                return bc[i-1].x + l.b*d
            end
        end # found seg start
    end # loop
    @assert ny != -99.0 "no point for $y found in bc"
    return ny
end

function findintersection( line_1::Line2D, line_2 :: Line2D ) :: Point2D
    x :: Float64 = 0.0
    y :: Float64 = 0.0
    if !( line_1.b ≈ line_2.b )
        x = (line_2.a - line_1.a) / (line_1.b - line_2.b);
        y = line_1.a + (x * line_1.b );
    else
        x = 0.0;
        y = line_1.a;
    end
    return Point2D( x, y );
end

function comparepoints( point_1 :: Point2DG, point_2 :: Point2DG ) :: Integer
    if( point_1.x > point_2.x )
        return 1;
    end
    if( point_1.x < point_2.x )
        return -1;
    end
    if( point_1.y > point_2.y )
        return 1;
    end
    if( point_1.y < point_2.y )
        return -1;
    end
    return 0;
end

# sorting for points
import Base.isless

function isless( point_1 :: Point2DG, point_2 :: Point2DG ) :: Bool
    return comparepoints( point_1, point_2 ) < 0
end

function marginalrate( point_1 :: Point2D, point_2 :: Point2D )::Float64
    mr :: Float64 = 0.0
    if !( point_2.x ≈ point_1.x )
        mr = 100.0 * (1-(point_2.y-point_1.y) / (point_2.x - point_1.x));
    else
        mr = VERTICAL;
        if( point_2.y < point_1.y )
            mr *= -1;
        end
    end
    return mr;
end

# approximate equality for points and lines
import Base.≈
#=
function ≈(left :: Point2D, right::Point2D )::Bool
   # (left.x ≈ right.x) && ( left.y ≈ right.y )
   # FIXME copied from C# version; can't remeber why I did this
   tentol = TOLERANCE
   ((abs(left.x ≈ right.x)<tentol) && (abs( left.y ≈ right.y ) < tentol))
end
=#

"""
Two lines are approximately equal if both their intercepts and slopes
are within `atol` of each other. Note `≈` is an alias for `isapprox`, so
`l1 ≈ l2` uses the default `LINE_TOLERANCE`; internally we call
`isapprox( l1, l2; atol=settings.line_tolerance )` so user settings are respected.
"""
function Base.isapprox(left :: Line2D, right::Line2D; atol :: Real = LINE_TOLERANCE )::Bool
   return (abs(left.a-right.a) <= atol) && (abs(left.b-right.b) <= atol)
end

function Base.isapprox(left :: Point2D, right::Point2D; atol :: Real = LINE_TOLERANCE )::Bool
    return (abs(left.x-right.x) <= atol) && (abs(left.y-right.y) <= atol)
end

function roundpoints!( bc :: BudgetConstraint )
    nbc = size( bc )[1]
    for i in 1:nbc
        p = Point2D(
            round( bc[i].x, digits=2, base=10),
            round( bc[i].y, digits=2, base=10))
        bc[i] = p
    end
end


function toarray( ps :: PointsSet ) :: BudgetConstraint
    bc = Array{Point2D,1}(undef,0)
    for p in ps
        push!( bc, p )
    end
    sort!( bc ) # , lt=isless
    bc
end

"""
True if `p2` is within `tol` (measured vertically, so in net-income units) of the
straight line from `p1` to `p3`. Always false if `p1` and `p3` have the same `x`
(a vertical segment), so the two points that make up a jump are never removed.
"""
function onsegment( p1 :: Point2D, p2 :: Point2D, p3 :: Point2D, tol :: Real ) :: Bool
    p3.x == p1.x && return false
    yhat = p1.y + (p3.y - p1.y) * (p2.x - p1.x) / (p3.x - p1.x)
    return abs( p2.y - yhat ) <= tol
end

"""
Remove redundant points and return the rest ordered in ascending gross income.
A point is removed if it lies within `line_tolerance` (vertically) of the straight
line between its neighbours. This removes both points on a straight stretch and
near-duplicate points that the recursion leaves either side of a kink.
If `round` is true, the remaining points are rounded to 2 decimal places.
"""
function censor( ps :: PointsSet, round :: Bool=true, line_tolerance :: Real=LINE_TOLERANCE ) :: BudgetConstraint
    bc = toarray( ps )
    i = 2
    while i <= length( bc ) - 1
        if onsegment( bc[i-1], bc[i], bc[i+1], line_tolerance )
            deleteat!( bc, i )
        else
            i += 1
        end
    end
    if round
        roundpoints!( bc )
    end
    return toarray( PointsSet( bc ))
end


"""
The recursive step. `p1` and `p4` are the points at the start and end of the interval,
and `p2` and `p3` the points `increment` inside each end, used to estimate the slope
there. All four are already known, so this evaluates `getnet` only at a new split
point and `increment` either side of it, and only for the halves that will actually
be explored (an interval narrower than `tolerance` is not).
"""
function generate_known!(
    bc       :: PointsSet,
    data     :: Dict,
    getnet   :: Function,
    depth    :: Integer,
    p1       :: Point2D,
    p2       :: Point2D,
    p3       :: Point2D,
    p4       :: Point2D,
    settings :: BCSettings ) :: Integer
    startpos = p1.x
    endpos = p4.x
    if depth > settings.maxdepth
        throw( "max depth exceeded $depth"  )
    end
    line1 = makeline( p1, p2 )
    line2 = makeline( p3, p4 )

    if isapprox( line1, line2; atol=settings.line_tolerance )
        push!( bc, p1 )
        push!( bc, p4 )
        return depth
    end
    p5 = findintersection( line1, line2 )
    if( p5.x <= startpos ) || ( p5.x >= endpos )
        anchor = startpos + (( endpos - startpos)/2.0)
    else
        anchor = p5.x
    end
    depth += 1
    explore_left = abs( startpos - anchor ) >= settings.tolerance
    explore_right = abs( anchor - endpos ) >= settings.tolerance
    if explore_left || explore_right
        pa = Point2D( anchor, getnet( data, anchor ))
    end
    #
    # explore to the left
    #
    if explore_left
        pa_left = Point2D( anchor-settings.increment, getnet( data, anchor-settings.increment ))
        depth = generate_known!( bc, data, getnet, depth, p1, p2, pa_left, pa, settings )
    end
    #
    # then the right
    #
    if explore_right
        pa_right = Point2D( anchor+settings.increment, getnet( data, anchor+settings.increment ))
        depth = generate_known!( bc, data, getnet, depth, pa, pa_right, p3, p4, settings )
    end
    return depth - 1
end

"""
Generate the raw points of a budget constraint between `startpos` and `endpos`,
adding them to `bc`. Evaluates the 4 points at and just inside each end, then
hands over to `generate_known!`.
"""
function generate!(
    bc       :: PointsSet,
    data     :: Dict,
    getnet   :: Function,
    depth    :: Integer,
    startpos :: Float64,
    endpos   :: Float64,
    settings :: BCSettings ) :: Integer
    if abs( startpos - endpos ) < settings.tolerance
        return depth
    end
    p1 = Point2D( startpos, getnet( data, startpos ))
    p2 = Point2D( startpos+settings.increment, getnet( data, startpos+settings.increment ))
    p3 = Point2D( endpos-settings.increment, getnet( data, endpos-settings.increment ))
    p4 = Point2D( endpos, getnet( data, endpos ))
    return generate_known!( bc, data, getnet, depth, p1, p2, p3, p4, settings )
end

"""
Make a budget constraint using function `getnet` to extract net incomes and `settings` (see above on this struct).
`data` should hold whatever your `getnet` function needs (parameters, a househols, etc.)
`getnet` should be a function of the form `net=f(data, gross)`. See the testcase for an example.
"""
function makebc( data :: Dict, getnet::Function, settings :: BCSettings = DEFAULT_SETTINGS ) :: BudgetConstraint
    bc = Array{Point2D,1}(undef,0)
    ps = PointsSet()
    depth = 0
    depth = generate!( ps, data, getnet, depth, settings.mingross, settings.maxgross, settings )
    bc = censor( ps, settings.round_output, settings.line_tolerance )
    bc;
end

"""
This takes a budget constraint and produces
a named tuple of METRs and Tax Credits for each one.
(really just 1 minus the slope and the intercept at that point).
Useful for annotating graphs and tables.
"""
function annotate_bc( bcpoints :: BudgetConstraint ) :: AbstractArray{NamedTuple}
    np = size( bcpoints )[1]
    out = []
    for i in 1:np-1
        l = makeline( bcpoints[i], bcpoints[i+1])
        outv = ( taxcredit=l.a, marginalrate=(1.0-l.b ))
        push!( out, outv )
    end
    out
end

"""
Covert a list of points into x an y vectors. Some plotters
may need this.
"""
function pointstoarray( bc :: BudgetConstraint ) :: Array{Float64,2}
    sz = size( bc, 1 )
    pts = zeros( Float64, sz, 2 )
    for b in 1:sz
        pts[b,1] = bc[b].x
        pts[b,2] = bc[b].y
    end
    pts
end

end # module
