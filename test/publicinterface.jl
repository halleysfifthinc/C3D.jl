@testitem "readc3d kwargs" setup=[TestUtils] begin
    using LazyArtifacts
    @test_nothrow readc3d(artifact"sample01/Eb015pr.c3d"; paramsonly=true)
    @test_nothrow readc3d(artifact"sample01/Eb015pr.c3d"; paramsonly=true, validate=false)
    @test_nothrow readc3d(artifact"sample03/gait-pig.c3d"; strip_prefixes=true)

    # issue #11
    @test_throws C3D.DuplicateMarkerError readc3d(artifact"sample00/Vicon Motion Systems/TableTennis.c3d"; strip_prefixes=true)
end

@testitem "numpointframes and numanalogframes" begin
    using LazyArtifacts
    # C3D length
    @test numpointframes(readc3d(artifact"sample36/18124framesi.c3d")) == 18124
    @test numpointframes(readc3d(artifact"sample36/18124framesf.c3d")) == 18124
    @test numpointframes(readc3d(artifact"sample36/36220framesi.c3d")) == 36220
    @test numpointframes(readc3d(artifact"sample36/36220framesf.c3d")) == 36220
    @test numpointframes(readc3d(artifact"sample36/72610framesi.c3d")) == 65535 # C3D.org mislabeled; confirmed via inspection in hex editor
    @test numpointframes(readc3d(artifact"sample36/72610framesf.c3d")) == 65535 # same for this one

    @test numanalogframes(readc3d(artifact"sample36/18124framesi.c3d")) == 0
    @test numanalogframes(readc3d(artifact"sample01/Eb015pr.c3d")) == 1800

    # Calling numanalogframes on out-of-spec (ANALOG:RATE not an integer multiple of
    # POINT:RATE) shouldn't throw
    evart = readc3d(artifact"sample11/evart.c3d")
    @test numanalogframes(evart) == numpointframes(evart) * evart.header.aspf
end

@testitem "Show" setup=[TestUtils] begin
using LazyArtifacts
# TableTennis.c3d, 128analogchannels.c3d, bigparlove.c3d, giant.c3d, and
# bad_parameter_section.c3d have duplicate labels
filter_duplicate_warnings() do
    readable_files = [
        artifact"sample15/FP1.C3D"
        artifact"sample15/FP2.C3D"
        artifact"sample17/128analogchannels.c3d"
        artifact"sample19/sample19.c3d"
        artifact"sample31/large01.c3d"
        artifact"sample31/large02.c3d"
        artifact"sample33/bigparlove.c3d"
        artifact"sample01/Eb015pr.c3d"
        artifact"sample03/gait-pig.c3d"
        artifact"sample00/Vicon Motion Systems/TableTennis.c3d"
        artifact"sample36/18124framesi.c3d"
        artifact"sample36/18124framesf.c3d"
        artifact"sample36/36220framesi.c3d"
        artifact"sample36/36220framesf.c3d"
        artifact"sample36/72610framesi.c3d"
        artifact"sample36/72610framesf.c3d"
        artifact"sample36/18124framesi.c3d"
        artifact"sample01/Eb015pr.c3d"
        artifact"sample16/basketball.c3d"
        artifact"sample16/giant.c3d"
        artifact"sample16/golf.c3d"
        artifact"sample29/Facial-Sing.c3d"
        artifact"sample29/OptiTrack-IITSEC2007.c3d"
        artifact"sample34/AlbertoINT.c3d"
        artifact"sample34/AlbertoREAL.c3d"
        artifact"sample34/Basketball.c3d"
        artifact"sample35/Mega Electronics Isokinetic EMG Angle Torque Sample File.c3d"
        artifact"sample01/Eb015pr.c3d"
        artifact"sample03/gait-pig.c3d"
        artifact"sample03/gait-pig-nz.c3d"
        artifact"sample01/Eb015pr.c3d"
        artifact"sample18/bad_parameter_section.c3d"
        artifact"sample27/kyowadengyo.c3d"
        artifact"sample24/MotionMonitorC3D.c3d"
    ]

    f = readc3d(artifact"sample01/Eb015pr.c3d")
    @test show(devnull, f) == nothing
    @test show(devnull, MIME("text/plain"), f) == nothing

    @testset "$file" for file in readable_files
        @test_internalconsistency readc3d(file)
        f = readc3d(file)
        @test_nothrow show(devnull, f)
        @test_nothrow show(devnull, MIME"text/plain"(), f)
        @test_nothrow show(devnull, f.groups[:POINT])
        @test_nothrow show(devnull, MIME"text/plain"(), f.groups[:POINT])
    end
end
end
