-- Curves. C_CurveUtil.CreateCurve makes a curve with no points,
-- SetType gives it a type, AddPoint adds a point, and Evaluate answers
-- the value of the curve at an input. The curve probe of the mana
-- reader uses one type, the step, so the simulation knows that type
-- only. A step curve snaps: an input answers the value of the last
-- point at or left of it. The input of a point answers that point's
-- value, so a point is the boundary of its two values.
--
-- Addon code may not hand a secret to a curve. The client raises on a
-- secret argument to SetType, to AddPoint, and to Evaluate, and the
-- simulation raises the same way. The game itself evaluates a curve on
-- the mana inside UnitPowerPercent, where the mana is a fraction from
-- 0 to 1 and the answer is secret whenever the mana is.
--
-- The knobs:
--   game.curves.made   how often CreateCurve ran
--   game.curves.all    the curves, in the order they were made
return function(world)
    local curves = { made = 0, all = {} }
    world.curves = curves

    local Curve = {}
    Curve.__index = Curve

    -- The client raises when addon code hands a secret to a curve.
    local function plain(value, what)
        assert(not world.secret:Is(value), "a secret value is not allowed as " .. what)
        return value
    end

    function Curve:SetType(curveType)
        self.curveType = plain(curveType, "the type of a curve")
    end

    function Curve:AddPoint(x, y)
        self.points[#self.points + 1] = {
            x = plain(x, "the x of a curve point"),
            y = plain(y, "the y of a curve point"),
        }
    end

    function Curve:GetPointCount()
        return #self.points
    end

    function Curve:Evaluate(x)
        x = plain(x, "the input of a curve")
        assert(self.curveType == Enum.LuaCurveType.Step, "the simulation knows the step curve only")
        if #self.points == 0 then return 0 end
        local points = {}
        for index, point in ipairs(self.points) do points[index] = point end
        table.sort(points, function(first, second) return first.x < second.x end)
        local value = points[1].y
        for _, point in ipairs(points) do
            if point.x <= x then value = point.y end
        end
        return value
    end

    C_CurveUtil = {}
    function C_CurveUtil.CreateCurve()
        curves.made = curves.made + 1
        local curve = setmetatable({ points = {} }, Curve)
        curves.all[#curves.all + 1] = curve
        return curve
    end
end
