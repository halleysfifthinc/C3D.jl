# Test that headers can read/write round-trip identically
@testitem "Write: headers" setup=[TestUtils] begin
    using LazyArtifacts
    using TOML: parsefile
    artifacts = keys(parsefile(find_artifacts_toml(@__FILE__)))
    @testset "artifact\"$art\"" for art in artifacts
        allfiles = filter(contains(r".c3d$"i), readdir_recursive(@artifact_str(art); join=true))
    @testset "File \"$(replace(fn, @artifact_str(art)*'/' => ""))\"" for fn in allfiles
        # Those files are incomplete (end is cut off)
        art == "sample13" && basename(fn) in ("Dance.c3d", "golfswing.c3d") &&
            continue

        ref, comp = compareheader(fn)
        @test ref == comp
    end
    end
end

# Test that groups can read/write round-trip identically
@testitem "Write: groups" setup=[TestUtils] begin
    using LazyArtifacts
    using TOML: parsefile
    using C3D: writesize
    artifacts = keys(parsefile(find_artifacts_toml(@__FILE__)))
    @testset "artifact\"$art\"" for art in artifacts
        allfiles = filter(contains(r".c3d$"i), readdir_recursive(@artifact_str(art); join=true))
    @testset "File \"$(replace(fn, @artifact_str(art)*'/' => ""))\"" for fn in allfiles
        f = readc3d(fn; paramsonly=true)
        gs = keys(f.groups)

        for g in gs
            @test write(IOBuffer(), f.groups[g]) == writesize(f.groups[g])
            @test ==(compare_parameters(f, g))
        end
    end
    end
end

# Test that parameters can read/write round-trip identically (trimmed white-space is
# ignored)
@testitem "Write: parameters" setup=[TestUtils] begin
    using LazyArtifacts
    using TOML: parsefile
    using C3D: writesize, endianness
    artifacts = keys(parsefile(find_artifacts_toml(@__FILE__)))
    @testset "artifact\"$art\"" for art in artifacts
        allfiles = filter(contains(r".c3d$"i), readdir_recursive(@artifact_str(art); join=true))
    @testset "File \"$(replace(fn, @artifact_str(art)*'/' => ""))\"" for fn in allfiles
        f = readc3d(fn; paramsonly=true)
        fio = open(fn)
        gs = keys(f.groups)
        ps = [ (g,p) for g in gs for p in keys(f.groups[g].params) ]

        for (g,p) in ps
            @test write(IOBuffer(), f.groups[g].params[p], endianness(f)) == writesize(f.groups[g].params[p])

            # :GROUP and :PARAMETER are placeholders that are replaced with the actual
            # group and parameter names
            expr = :(==(compare_parameters($f, :GROUP, :PARAMETER)))
            expr.args[2].args[3] = QuoteNode(g) # replace :GROUP with g
            expr.args[2].args[4] = QuoteNode(p) # same for :PARAMETER

            # eval so that the group and parameter symbols appear as literals for
                # readability if the test fails
            @eval @test $expr
        end
    end
    end
end

@testitem "Write: data" setup=[TestUtils] begin
    using LazyArtifacts
    using TOML: parsefile
    artifacts = keys(parsefile(find_artifacts_toml(@__FILE__)))
    # every artifact is read in full, including the files with duplicate labels
    filter_duplicate_warnings() do
    @testset "artifact\"$art\"" for art in artifacts
        allfiles = filter(contains(r".c3d$"i), readdir_recursive(@artifact_str(art); join=true))
    @testset "File \"$(replace(fn, @artifact_str(art)*'/' => ""))\"" for fn in allfiles
        # these 2 artifact"sample30" files have incorrectly formated residuals that we don't
        # intend to replicate/match (we fail to read because of the incorrect residuals)
        fn == artifact"sample30/admarche2.c3d" && continue
        fn == artifact"sample30/marche281.c3d" && continue

        # this is an out-of-spec file where the ANALOG:RATE is not an integer multiple of the
        # POINT:RATE. We will read this, but we will not support writing this
        fn == artifact"sample11/evart.c3d" && continue

        failanalog=false

        # non-integer samples in original file that are correctly(?) rounded to integers on write
        # Absolute difference of [2.6020852f-17, 5.2041704f-17], 2 samples
        fn == artifact"sample00/Innovative Sports Training/Static Pose.c3d" && (failanalog=true;)
        # Absolute difference of 8.673617f-18, 2 samples
        fn == artifact"sample00/Innovative Sports Training/Gait with EMG.c3d" && (failanalog=true;)

        ref, comp = comparedata(fn)
        refdata, (refpoint, refresidual, refanalog) = ref
        compdata, (comppoint, compresidual, companalog) = comp

        nan_equal(x,y) = (isnan(x) && isnan(y)) || x == y
        passpoint = @test mapreduce(nan_equal, &, refpoint, comppoint)
        passresidual = @test mapreduce(nan_equal, &, refresidual, compresidual)
        passanalog = @test mapreduce(nan_equal, &, refanalog, companalog) broken=failanalog
        fails = any(p -> !(p isa Test.Pass), (passpoint, passresidual, passanalog))

        # artifact"sample27/kyowadengyo.c3d" contains analog contentful(?) channels scaled by
        # zero; leading to differences betwee original and written data; although the
        # read/processed data in the analog channels remains the same (±0)
        fn == artifact"sample27/kyowadengyo.c3d" && (fails=true;)

        # residuals are (incorrectly) stored as unsigned int's but (correctly) written as signed ints
        fn == artifact"sample05/vicon512.c3d" && (fails=true;)
        fn == artifact"sample03/gait-pig-nz.c3d" && (fails=true;)
        fn == artifact"sample12/c24089 13.c3d" && (fails=true;) # slow read; add to benchmarks and/or profile
        fn == artifact"sample07/16bitanalog.c3d" && (fails=true;)
        fn == artifact"sample23/Vicon_analysis.c3d" && (fails=true;)
        # the following also have (one-time) floating-point non-cummutativity in the analog data
        fn == artifact"sample17/128analogchannels.c3d" && (fails=true;)
        fn == artifact"sample26/Capture0002.c3d" && (fails=true;)
        fn == artifact"sample26/Capture0003.c3d" && (fails=true;)
        fn == artifact"sample26/Capture0004.c3d" && (fails=true;)
        fn == artifact"sample26/Capture0008_Standing.c3d" && (fails=true;)
        fn == artifact"sample26/Standing_Hybrid_2.c3d" && (fails=true;)
        fn == artifact"sample26/Walking_Hybrid_1_1.c3d" && (fails=true;)
        fn == artifact"sample26/Walking_Hybrid_1_2.c3d" && (fails=true;)
        fn == artifact"sample26/Walking_Hybrid_1_3.c3d" && (fails=true;)
        fn == artifact"sample26/Walking_Hybrid_1_4.c3d" && (fails=true;)
        fn == artifact"sample26/Walking_Hybrid_1_5.c3d" && (fails=true;)
        fn == artifact"sample26/Walking_Hybrid_2.c3d" && (fails=true;)

        # floating-point non-commutativity in analog data; these changes are one-time (ie if
        # read then write the same file sequentially, all files after the first will be exactly
        # identical)
        # 52.0f0 * -0.05f0 / -0.05f0 != 52.0f0
        fn == artifact"sample00/Codamotion/codamotion_gaitwands_19970212.c3d" && (fails=true;)
        # (-27.32653f0 * (1.0f0 * 0.0048828125f0) / (1.0f0 * 0.0048828125f0) + -0.0f0 != -27.32653f0
        fn == artifact"sample24/MotionMonitorC3D.c3d" && (fails=true;)

        # Compare raw binary data from original and written files
        if checkindex(Bool, eachindex(refdata), length(compdata))
            @test @view(refdata[begin:length(compdata)]) == compdata broken=fails
        elseif checkindex(Bool, eachindex(compdata), length(refdata))
            @test refdata == @view(compdata[begin:length(refdata)]) broken=fails
        end
    end
    end
    end
end

@testitem "Write: whole file" setup=[TestUtils] begin
    using LazyArtifacts
    using TOML: parsefile
    artifacts = keys(parsefile(find_artifacts_toml(@__FILE__)))
    # every artifact is read in full, including the files with duplicate labels
    filter_duplicate_warnings() do
    @testset "artifact\"$art\"" for art in artifacts
        allfiles = filter(contains(r".c3d$"i), readdir_recursive(@artifact_str(art); join=true))
    @testset "File \"$(replace(fn, @artifact_str(art)*'/' => ""))\"" for fn in allfiles
        # these 2 artifact"sample30" files have incorrectly formated residuals that we don't
        # intend to replicate/match (we fail to read because of the incorrect residuals)
        fn == artifact"sample30/admarche2.c3d" && continue
        fn == artifact"sample30/marche281.c3d" && continue

        # this is an out-of-spec file where the ANALOG:RATE is not an integer multiple of the
        # POINT:RATE. We will read this, but we will not support writing this
        fn == artifact"sample11/evart.c3d" && continue

        p, io = mktemp()
        writec3d(io, readc3d(fn))
        close(io)
        comparefiles(fn, p; ignore_parameters=[(:MANUFACTURER, :EDITED)])
    end
    end
    end
end

# Groups that share a gid (e.g. groups with different names and the same gid in the file that
# was read) are split when written: later groups get an unused gid. A parameter object in more
# than one group is written once per group, with that group's gid, so it is read back as
# independent parameters with the same contents.
@testitem "Write: groups that share a gid or parameter" setup=[TestUtils] begin
    using LazyArtifacts
    using C3D: gid, data
    f = readc3d(artifact"sample01/Eb015pr.c3d")
    fploc, subject = (collect(keys(f.groups[k])) for k in (:FPLOC, :SUBJECT))
    f.groups[:SUBJECT].gid = f.groups[:FPLOC].gid
    f.groups[:SUBJECT].params[:INT] = f.groups[:FPLOC].params[:INT]
    g = roundtrip(f).groups

    @test allunique(gid.(values(g)))
    @test gid(g[:FPLOC]) == 4
    @test collect(keys(g[:FPLOC])) == fploc
    @test collect(keys(g[:SUBJECT])) == [subject; :INT]
    @test g[:SUBJECT].params[:INT] !== g[:FPLOC].params[:INT]
    @test data(g[:SUBJECT].params[:INT]) == data(g[:FPLOC].params[:INT])
    @test all(gid(p) == gid(grp) for grp in values(g) for p in values(grp.params))
end

# A group created without a gid (gid 0) gets one when written: its parameters' gid if no other
# group has it, otherwise the first unused gid
@testitem "Write: gids of new groups" begin
    using LazyArtifacts
    using C3D: Group, Parameter, gid
    f = readc3d(artifact"sample01/Eb015pr.c3d") # groups have gids 1-5
    f.groups[:NEW] = Group("NEW", "")
    f.groups[:NEW].params[:X] = Parameter("X", "", 1.0f0; gid=2) # ANALOG's gid
    f.groups[:OTHER] = Group("OTHER", "")
    f.groups[:OTHER].params[:Y] = Parameter("Y", "", 1.0f0; gid=10) # an unused gid
    writec3d(IOBuffer(), f)

    @test allunique(gid.(values(f.groups)))
    @test gid(f.groups[:OTHER]) == 10
end

@testitem "Write: fractional ANALOG:SCALE with SCALE2" setup=[TestUtils] begin
    using LazyArtifacts
    using C3D: Parameter, gid
    f = readc3d(artifact"sample01/Eb015pr.c3d")
    A = f.groups[:ANALOG]
    # The existence of a multipled (ie 2+) "SCALE" parameter used to trigger (buggy) code
    # that made an intermediate conversion of all SCALE values to Ints, which would fail to
    # round-trip
    A.params[:SCALE2] = Parameter("SCALE2", "", Float32[]; gid=gid(A))

    @test roundtrip(f).analog == f.analog
end

# ANALOG:USED == 1 with ANALOG:OFFSET and SCALE arrays longer than one element shouldn't throw error
@testitem "Write: single analog channel" setup=[TestUtils] begin
    using LazyArtifacts
    f = readc3d(artifact"sample01/Eb015pr.c3d")
    channel = first(keys(f.analog))
    data = f.analog[channel]
    f.groups[:ANALOG].params[:USED].payload.data = 1
    filter!(p -> first(p) == channel, f.analog)

    @test roundtrip(f).analog[channel] == data
end

@testitem "Write: MANUFACTURER:EDITED" setup=[TestUtils] begin
    using LazyArtifacts
    using C3D: Parameter, ScalarParameter

    # One or more writes shouldn't add any MANUFACTURER:EDITED entries to the original
    # in-memory file
    edits(f) = f.groups[:MANUFACTURER][Vector{String}, :EDITED]
    f = readc3d(artifact"sample01/Eb015pr.c3d") # has no MANUFACTURER group
    first_write = roundtrip(f)
    second_write = roundtrip(f)
    @test !haskey(f.groups, :MANUFACTURER)
    @test length(edits(first_write)) == 1
    @test length(edits(second_write)) == 1
    # a file read back is a new source, so writing it adds a second entry
    @test length(edits(roundtrip(first_write))) == 2

    # Refusing to write out-of-spec files shouldn't modify in-memory file either
    evart = readc3d(artifact"sample11/evart.c3d") # has no MANUFACTURER group
    @test_throws ArgumentError writec3d(IOBuffer(), evart)
    @test !haskey(evart.groups, :MANUFACTURER)

    edited(x::Vector) = Parameter("EDITED", "", x)
    # A numeric array with one element is read as a scalar
    edited(x::Number) = Parameter(0, 0, false, 0, "EDITED", "", ScalarParameter(x))
    # Weird files with scalar/vector numeric EDITED entries should convert to string (so we
    # can write our own normal entry)
    @testset for record in (Int8[1, 2], Int16[1, 2], Float32[1.5, 2.5],
                            Int8(1), Int16(1), 1.5f0)
        f = readc3d(artifact"sample01/Eb015pr.c3d") # has no MANUFACTURER group
        manufacturer = valtype(f.groups)("MANUFACTURER", "")
        manufacturer.params[:EDITED] = edited(record)
        f.groups[:MANUFACTURER] = manufacturer

        written = roundtrip(f).groups[:MANUFACTURER][Vector{String}, :EDITED]
        @test length(written) == length(record) + 1
        @test written[begin:end-1] == string.(vcat(record))
        @test f.groups[:MANUFACTURER][:EDITED] === record
    end
end
