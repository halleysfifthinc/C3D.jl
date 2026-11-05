abstract type AbstractParameter{T,N} end

"""
    InvalidRecordError(msg)

A group or parameter record is invalid (e.g. bad pointer from the previous record, etc.)
"""
struct InvalidRecordError <: Exception
    msg::String
end

function Base.showerror(io::IO, e::InvalidRecordError)
    print(io, "InvalidRecordError: ", e.msg)
end

# Parameter format description https://www.c3d.org/HTML/Documents/parameterformat1.htm
mutable struct Parameter{P<:AbstractParameter}
    const pos::Int
    gid::Int8 # Group ID
    const locked::Bool # Locked if nl < 0
    const np::Int16 # Pointer in bytes to the start of next group/parameter (officially supposed to be signed)
    const _name::Vector{UInt8} # Character set should be A-Z, 0-9, and _ (lowercase is ok)
    name::Symbol
    const _desc::Vector{UInt8} # Character set should be A-Z, 0-9, and _ (lowercase is ok)
    const payload::P
end

# Array format description https://www.c3d.org/HTML/Documents/parameterarrays1.htm
struct ArrayParameter{T,N} <: AbstractParameter{T,N}
    elsize::Int8
    # -1 => Char data
    #  1 => Byte data
    #  2 => Int16 data
    #  4 => Float data

    nd::UInt8
    dims::Vector{Int} # Vector of bytes (Int8 technically) describing array dimensions
    data::Array{T,N}
end

struct StringParameter <: AbstractParameter{String,1}
    data::Vector{String}
end

function StringParameter(s::String)
    return StringParameter([s])
end

function StringParameter(v::Vector{<:Number})
    return StringParameter(string.(v))
end

mutable struct ScalarParameter{T} <: AbstractParameter{T,0}
    data::T
end

function Parameter(pos, gid, lock, np, name, desc, payload)
    return Parameter(pos, convert(Int8, gid), lock, convert(Int16, np),
        Vector{UInt8}(name), Symbol(name), Vector{UInt8}(desc), payload)
end

function Parameter(name, desc, payload::P; gid=0, locked=signbit(gid)) where {P<:Union{Vector{String},String}}
    return Parameter(0, gid, locked, 0, name, desc, StringParameter(payload))
end

function Parameter(name, desc, payload::AbstractArray{T,N}; gid=0, locked=signbit(gid)) where {T<:Union{Int8,Int16,Float32},N}
    return Parameter(0, gid, locked, 0, name, desc,
        ArrayParameter{T,N}(sizeof(T), ndims(payload), collect(size(payload)), payload))
end

function Parameter(name, desc, payload::T; gid=0, locked=signbit(gid)) where {T <: Union{UInt8,UInt16,Float32}}
    return Parameter(0, gid, locked, 0, name, desc, ScalarParameter{T}(payload))
end

function Parameter{StringParameter}(p::Parameter{ScalarParameter{T}}) where T
    return Parameter{StringParameter}(p.pos, p.gid, p.locked, p.np, p._name, p.name,
        p._desc, StringParameter(string(p.payload.data)))
end

function Parameter{StringParameter}(p::Parameter{T}) where T <: Union{StringParameter, ArrayParameter{U,1} where U}
    return Parameter{StringParameter}(p.pos, p.gid, p.locked, p.np, p._name, p.name,
        p._desc, StringParameter(copy(p.payload.data)))
end

function Base.unsigned(p::Parameter{<:AbstractParameter{T}}) where {T <: Number}
    return Parameter(p.pos, p.gid, p.locked, p.np, p._name, p.name, p._desc, unsigned(p.payload))
end

function Base.unsigned(p::ArrayParameter{T,N}) where {T,N}
    uT = unsigned(T)
    return ArrayParameter{uT,N}(p.elsize, p.nd, p.dims, unsigned.(p.data))
end

function Base.unsigned(p::ScalarParameter{T}) where T
    uT = unsigned(T)
    return ScalarParameter{uT}(unsigned(p.data))
end

function Base.:(==)(p1::Parameter, p2::Parameter)
    return p1.gid === p2.gid && p1.name === p2.name && typeof(p1.payload) === typeof(p2.payload) &&
        p1.payload.data == p2.payload.data
end

function Base.hash(p::Parameter, h::UInt)
    h = hash(p.gid, h)
    h = hash(hash(p.name), h)
    h = hash(p.payload.data, h)
    return h
end

gid(@nospecialize p::Parameter) = abs(p.gid)
name(@nospecialize p::Parameter) = p.name
namelength(@nospecialize p::Parameter) = length(p._name)
fileposition(@nospecialize p::Parameter) = p.pos

payload(p::Parameter{ArrayParameter{T,N}}) where {T,N} = getfield(p, :payload)
payload(p::Parameter{StringParameter}) = getfield(p, :payload)
payload(p::Parameter{ScalarParameter{T}}) where T = getfield(p, :payload)

data(p::Parameter{ArrayParameter{T,N}}) where {T,N} = getfield(payload(p), :data)
data(p::Parameter{StringParameter}) = getfield(payload(p), :data)
data(p::Parameter{ScalarParameter{T}}) where T = getfield(payload(p), :data)

function Base.show(io::IO, p::Parameter{P}) where P
    print(io, ":$(p.name)")

    elsize = _elsize(p)
    elt = elsize == -1 ? String :
          elsize == 1  ? UInt8 :
          elsize == 2 ? UInt16 : Float32

    printstyled(io, "::$elt "; color=:light_black)
    if elt <: String
        if _ndims(p) > 1
            printstyled(io, "@ $(_size(p)[2:end]) "; bold=true, color=:light_black)
        end
    elseif prod(_size(p)) > 1
        printstyled(io, "@ $(_size(p)) "; bold=true, color=:light_black)
    end

    # TODO: Print numbers in REPL number literal colors
    if elt <: String && _ndims(p) == 1
        print(io, repr(p.payload.data))
    else
        print(IOContext(io, :compact=>true), p.payload.data)
    end
end

function Base.show(io::IO, ::MIME"text/plain", p::Parameter{P}) where P
    print(io, "Parameter(:$(p.name)")
    if !isempty(p._desc)
        print(io, ", ")
        printstyled(io, "\"", transcode(String, transcode(UInt16, copy(p._desc))), "\""; color=:light_black)
    end
    print(io, ")")
    elsize = _elsize(p)
    elt = elsize == -1 ? String :
          elsize == 1  ? UInt8 :
          elsize == 2 ? UInt16 : Float32

    printstyled(io, "::$elt "; color=:light_black)
    if elt <: String
        if _ndims(p) > 1
            printstyled(io, "@ $(_size(p)[2:end]) "; bold=true, color=:light_black)
        end
    elseif _ndims(p) > 1
        printstyled(io, "@ $(_size(p)) "; bold=true, color=:light_black)
    end


    print(io, "\n  ", p.payload.data)
end

function _elsize(::Parameter{P}) where P <: Union{StringParameter,ScalarParameter{String},ArrayParameter{String}}
    return -1
end

function _elsize(::Parameter{<:Union{ArrayParameter{T},ScalarParameter{T}}}) where T
    return sizeof(T)
end

function _ndims(p::Parameter{StringParameter})
    return length(p.payload.data) > 1 ? 2 : 1
end

_ndims(p::Parameter{ScalarParameter{String}}) = 1

function _ndims(p::Parameter{ScalarParameter{T}}) where T
    return 0
end

function _ndims(p::Parameter{ArrayParameter{T,N}}) where {T,N}
    return ndims(p.payload.data)
end

function _ndims(p::Parameter{ArrayParameter{String,N}}) where {N}
    if iszero(prod(size(p.payload.data)))
        return ndims(p.payload.data)
    else
        return ndims(p.payload.data)+1
    end
end

function _size(p::Parameter{StringParameter})
    if length(p.payload.data) > 1
        return maximum(length, p.payload.data), length(p.payload.data)
    elseif isempty(p.payload.data)
        return 0
    else
        return (length(only(p.payload.data)),)
    end
end

function _size(p::Parameter{ScalarParameter{T}}) where T
    return (length(p.payload.data),)
end

function _size(p::Parameter{ArrayParameter{T,N}}) where {T,N}
    return size(p.payload.data)
end

function _size(p::Parameter{ArrayParameter{String,N}}) where {N}
    if iszero(prod(size(p.payload.data)))
        return size(p.payload.data)
    else
        return (maximum(length, p.payload.data; init=0), size(p.payload.data)...)
    end
end

# Reads and checks the start of a group or parameter record (name length, group ID, and
# name), which is the same for both. `kind` is "Group" or "Parameter", for error messages
function _readrecordstart(io::IO, kind::String)
    pos = position(io)
    nl = read(io, Int8)
    # A negative name length means the record is locked. `Int` before `abs`, because
    # `abs(typemin(Int8))` overflows
    abs(Int(nl)) ∈ 1:typemax(Int8) || throw(InvalidRecordError(
        "$kind record at byte 0x$(string(pos; base=16)) has an invalid name length of $nl"))
    gid = read(io, Int8)
    gid != 0 || throw(InvalidRecordError(
        "$kind record at byte 0x$(string(pos; base=16)) has a group ID of 0"))
    _name = read(io, abs(nl))
    # The callers convert control chars in the name to '_'. A name of only control chars
    # would be meaningless (and likely only caused by a bad pointer)
    any(!iscntrl∘Char, _name) || throw(InvalidRecordError(
        "$kind record at byte 0x$(string(pos; base=16)) has a name of only control \
characters"))
    return pos, nl, gid, _name
end

function readparam(io::IO, ::Type{END}) where {END<:AbstractEndian}
    pos, nl, gid, _name = _readrecordstart(io, "Parameter")
    locked = signbit(nl)
    name = Symbol(replace(transcode(String, rstrip_vectorstring(!isspace∘Char, view(_name, :))), r"[^a-zA-Z0-9_]" => '_'))

    # @debug "Parameter $name at $pos has unofficially supported characters.
        # Unexpected results may occur" maxlog=occursin(r"[^a-zA-Z0-9_ ]", transcode(String, copy(_name)))

    np = read(io, END(Int16))

    elsize = read(io, Int8)
    if elsize == -1
        T = String
    elseif elsize == 1
        T = Int8
    elseif elsize == 2
        T = Int16
    elseif elsize == 4
        T = eltype(END)
    else
        throw(InvalidRecordError("Parameter $name at byte 0x$(string(pos; base=16)) has a \
bad type size. Got $(elsize), but only -1 (Char), 1 (Int8), 2 (Int16) and 4 (Float32) are \
valid"))
    end

    nd = read(io, UInt8)
    local data::AbstractArray
    if nd > 0
        dims = Int.(read!(io, Array{UInt8}(undef, nd)))
        if nd === 2
            data = _readarrayparameter(io, END(T), (dims[1], dims[2]))
        elseif nd === 3
            data = _readarrayparameter(io, END(T), (dims[1], dims[2], dims[3]))
        else
            # data = _readarrayparameter(io, END(T), ntuple(i -> dims[i], nd))
            data = _readarrayparameter(io, END(T), (dims...,))
        end
    else
        data = _readscalarparameter(io, END(T))
    end

    dl = read(io, UInt8)::UInt8
    desc = copy(rstrip_vectorstring(read(io, dl)))

    pointer = pos + np + abs(nl) + 2
    # @debug "wrong pointer in $name" position(io) pointer maxlog=(position(io) != pointer)

    if nd > 0
        @assert @isdefined(dims) "dims should be defined if `nd > 0`"
        if elsize == -1
            if nd ≤ 2 # Vector{String}
                payload = StringParameter(data::Vector{String})
            else
                payload = ArrayParameter(elsize, nd, collect(size(data::Array{String}))::Vector{Int}, data::Array{String})
            end
        elseif isone(prod(dims))
            # In the event of an 'array' parameter with only one element
            payload = ScalarParameter(only(data))
        else
            payload = ArrayParameter(elsize, nd, collect(dims), data)
        end
    else
        payload = ScalarParameter(only(data))
    end

    return Parameter(pos, gid, locked, np, _name, name, desc, payload)
end

function _readscalarparameter(io::IO, END::Type{<:AbstractEndian{T}}) where {T}
    return [read(io, END)]
end

function _readscalarparameter(io::IO, ::Type{<:AbstractEndian{String}})
    return [rstrip(x -> iscntrl(x) || isspace(x), transcode(String, read(io, UInt8)))]
end

function _readarrayparameter(io::IO, END::Type{<:AbstractEndian{T}}, dims) where {T}
    U = eltype(END) <: VaxFloat ? Float32 : eltype(END)
    a = Array{U}(undef, dims)
    return read!(io, a, END)
end

rstrip_vectorstring(s) = rstrip_vectorstring((c -> !isspace(c) && !iscntrl(c))∘Char, s)
function rstrip_vectorstring(f, s)
    l = findlast(f, s)
    if isnothing(l)
        return @view s[end:end-1]
    else
        return @view s[begin:l]
    end
end

function _readarrayparameter(io::IO, ::Type{<:AbstractEndian{String}}, dims)::Array{String}
    # tdata::AbstractArray{UInt8} = Array{UInt8}(undef, dims)
    # read!(io, tdata)
    _tdata = Vector{UInt8}(undef, prod(dims))
    read!(io, _tdata)
    tdata = reshape(_tdata, dims)

    local data::AbstractArray{String}
    if length(dims) > 1
        _, rdims... = dims
        data = Array{String}(undef, rdims)::Array{String}
        temp = Vector{UInt16}(undef, dims[1])
        for ijk::CartesianIndex in CartesianIndices(data)
            temp .= tdata[:, ijk]
            data[ijk] = transcode(String,
                rstrip_vectorstring(convert(Vector{UInt16}, temp)))
            # @debug "" @view(tdata[:, ijk]), data[ijk]
        end
    else
        data = [ transcode(String, rstrip_vectorstring(convert(Vector{UInt16}, _tdata))) ]
    end
    return data
end

function Base.write(
    io::IO, p::Parameter{P}, ::Type{END}; last::Bool=false
) where {P,END<:AbstractEndian}
    nb = 0
    nb += write(io, flipsign(Int8(length(p._name)), -1*p.locked))
    nb += write(io, p.gid)
    nb += write(io, p._name)

    np::UInt16 = 5 + _ndims(p) + prod(_size(p))*abs(_elsize(p)) + length(p._desc)
    nb += write(io, last ? 0x0000 : END(UInt16)(np))

    elsize = _elsize(p)
    ndims = _ndims(p)
    dims = _size(p)

    nb += write(io, elsize |> Int8)
    nb += write(io, ndims |> Int8)
    if ndims > 0
        nb += sum(write.(io, UInt8.(dims)))
    end

    elt = elsize == -1 ? Char :
          elsize == 1  ? UInt8 :
          elsize == 2 ? UInt16 : eltype(END)

    if elt <: Char
        if ndims > 1
            for s in p.payload.data
                _nb = write(io, UInt8.(transcode(UInt16, s)))
                _nb += write(io, collect(Iterators.repeated(0x00, Int(dims[1]) - _nb )))
                nb += _nb
            end
        else
            if p.payload.data isa Vector{String}
                if isempty(p.payload.data)
                    nb += sum(x -> write(io, 0x00), Iterators.repeated(0x00, prod(dims)); init=0)
                else
                    nb += write(io, UInt8.(transcode(UInt16, only(p.payload.data))))
                end
            else
                nb += write(io, UInt8.(transcode(UInt16, p.payload.data)))
            end
        end
    else
        if elt <: Integer
            nb += sum(write.(io, END(elt).(p.payload.data .% elt)))
        else
            nb += sum(write.(io, END(elt).(p.payload.data)))
        end
    end

    nb += write(io, UInt8(length(p._desc)))
    if !isempty(p._desc)
        nb += write(io, UInt8.(transcode(UInt16, p._desc)))
    end

    return nb
end

function writesize(p::Parameter{P})::Int where {P}
    return 7 + namelength(p) + length(p._desc) + _ndims(p) + prod(_size(p))*abs(_elsize(p))
end

