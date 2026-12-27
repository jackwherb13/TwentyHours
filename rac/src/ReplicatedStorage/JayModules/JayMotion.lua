-- All motion is evaluated locally; no uploaded animation assets are required.
local Motion = {}
local A = CFrame.Angles
local function ang(x,y,z) return A(math.rad(-(x or 0)),math.rad(y or 0),math.rad(z or 0)) end
local function blend(a,b,t)
    local out = {}
    for _,name in ipairs(Motion.Joints) do out[name] = (a[name] or CFrame.identity):Lerp(b[name] or CFrame.identity,t) end
    return out
end
Motion.Joints = {"Root","Waist","Neck","LeftShoulder","LeftElbow","LeftWrist","RightShoulder","RightElbow","RightWrist","LeftHip","LeftKnee","LeftAnkle","RightHip","RightKnee","RightAnkle"}
local frames = {
    Pickup = {
        {0,{}},
        {.3,{Waist=ang(17),Neck=ang(-10),RightShoulder=ang(-48,0,-14),RightElbow=ang(-32),LeftShoulder=ang(12,0,18)}},
        {.72,{Waist=ang(27),RightShoulder=ang(-78,0,-12),RightElbow=ang(-12),RightWrist=ang(8),LeftShoulder=ang(5,0,24)}},
        {1.35,{Waist=ang(-9),Neck=ang(-8,-14),RightShoulder=ang(-112,0,-14),RightElbow=ang(-35),RightWrist=ang(-10),LeftShoulder=ang(-18,0,24)}},
        {2.2,{Waist=ang(-7),Neck=ang(8,-17),RightShoulder=ang(-110,0,-14),RightElbow=ang(-35),LeftShoulder=ang(-18,0,24)}},
        {2.7,{Waist=ang(14),RightShoulder=ang(-58,0,-12),RightElbow=ang(-12),LeftShoulder=ang(10,0,20)}},
        {3.25,{}}
    },
    LockerGrab = {
        {0,{}},
        {.5,{Waist=ang(11,12),LeftShoulder=ang(-72,0,20),LeftElbow=ang(-24),Neck=ang(0,-16)}},
        {1.0,{Waist=ang(5,-16),LeftShoulder=ang(-52,0,65),LeftElbow=ang(-42),RightShoulder=ang(-78,0,-8),RightElbow=ang(-16)}},
        {1.35,{Waist=ang(20),LeftShoulder=ang(-35,0,48),RightShoulder=ang(-90,0,-9),RightElbow=ang(-8)}},
        {2.05,{Waist=ang(-12),Neck=ang(7,-12),RightShoulder=ang(-115,0,-14),RightElbow=ang(-34),LeftShoulder=ang(15,0,32)}},
        {2.85,{Waist=ang(-7),Neck=ang(7,-16),RightShoulder=ang(-111,0,-14),RightElbow=ang(-34),LeftShoulder=ang(10,0,28)}},
        {3.3,{Waist=ang(14),RightShoulder=ang(-58,0,-12),RightElbow=ang(-12)}},
        {3.85,{}}
    },
}
function Motion.Pose(state,t,phase)
    if state=="Carry" then
        local p=Motion.Pose("Walk",t)
        p.RightShoulder=ang(-112,0,-14); p.RightElbow=ang(-35); p.Waist=ang(-5)
        return p
    elseif state=="Hang" then
        return {RightShoulder=ang(-125,0,-8),RightElbow=ang(-12),LeftShoulder=ang(-65,0,15),Waist=ang(8)}
    elseif state=="Threat" then
        local s=math.sin(math.clamp(t/1.2,0,1)*math.pi)
        return {Waist=ang(15*s),Neck=ang(-12*s),RightShoulder=ang(-55*s,0,-18*s),LeftShoulder=ang(-55*s,0,18*s),RightElbow=ang(-45*s),LeftElbow=ang(-45*s)}
    end
    if frames[state] then
        local f=frames[state]
        for i=2,#f do
            if t <= f[i][1] then
                local s=math.clamp((t-f[i-1][1])/(f[i][1]-f[i-1][1]),0,1)
                return blend(f[i-1][2],f[i][2],s*s*(3-2*s))
            end
        end
        return blend({}, {}, 0)
    end
    local p = {}
    local moving = state == "Walk" or state == "Run"
    local run = state == "Run"
    local w=phase or t*(run and 10.5 or 7)
    local s=math.sin(w)
    local lean=moving and (run and 14 or 3) or 0
    p.Root=CFrame.new(0,moving and (1-math.cos(2*w))*(run and .045 or .018) or math.sin(t*1.8)*.012,0)
    -- The saved mesh faces +Z in its joint frame: forward lean is +X.
    p.Waist=ang(-lean,moving and s*(run and 3 or 2) or 0,moving and math.cos(w)*1.2 or 0)
    p.Neck=ang(lean*.45,0,run and -2 or 0)
    for _,side in ipairs({"Left","Right"}) do
        local sign=side=="Left" and 1 or -1
        local swing=s*sign
        local recovery=math.max(0,-math.cos(w+(sign==1 and 0 or math.pi)))
        local knee=moving and (4+recovery^2*(run and 64 or 34)) or 3
        p[side.."Hip"]=ang(moving and swing*(run and 36 or 24) or 0)
        -- Knees fold backward; elbows fold forward, opposite to the old cycle.
        p[side.."Knee"]=ang(-knee)
        p[side.."Ankle"]=ang(moving and (-swing*10+knee*.20) or 2)
        p[side.."Shoulder"]=ang(moving and -swing*(run and 30 or 17) or 0,0,-sign*4)
        p[side.."Elbow"]=ang(run and 65+10*swing or 14+5*swing)
        p[side.."Wrist"]=CFrame.identity
    end
    return p
end
Motion.Duration={Pickup=3.25,LockerGrab=3.85,Carry=30,Hang=1.1,Threat=1.2}
Motion.Contact={Pickup=.72,LockerGrab=1.35}
Motion.Release={Pickup=2.7,LockerGrab=3.3}
-- Keep running through the approach cue. Blend only the reaching joints.
function Motion.Threat(p, elapsed)
    local weight=math.sin(math.clamp(elapsed/Motion.Duration.Threat,0,1)*math.pi)
    if weight<0.001 then return end
    local reach=Motion.Pose("Threat",Motion.Duration.Threat/2)
    for name, target in pairs(reach) do
        p[name]=p[name]:Lerp(target,weight)
    end
end
function Motion.Doorway(p,weight,running)
    local a=math.clamp(weight,0,1)
    p.Waist=p.Waist*ang((running and -10 or -17)*a,15*a,3*a)
    p.Neck=p.Neck*ang(-5*a,-12*a,0)
    p.LeftShoulder=p.LeftShoulder*ang(12*a,0,5*a)
    p.RightShoulder=p.RightShoulder*ang(-8*a,0,-5*a)
    p.LeftElbow=p.LeftElbow*ang(12*a)
    p.RightElbow=p.RightElbow*ang(12*a)
end
return Motion
