function peek_raw(ps::ParseState, n::Integer=1)::String
    t = peek_full_token(ps, n)
    String(ps.stream.textbuf[t.first_byte:t.last_byte])
end

function jlx_context(ps::ParseState)
    ParseState(ps;
               range_colon_enabled=true,
               space_sensitive=false,
               where_enabled=true,
               for_generator=false,
               end_symbol=false,
               whitespace_newline=true)
end

function parse_jlx_attribute(ps::ParseState)
    k = peek(ps)
    if k == K"\""
        bump(ps, TRIVIA_FLAG) # "
        while peek(ps) != K"\"" && peek(ps) != K"error"
            if peek(ps) == K"EndMarker"
                m = position(ps)
                emit(ps, m, K"error", error="expected closing double quote for JLX attribute value")
                return
            end
            
            bump(ps)
        end
        bump(ps, TRIVIA_FLAG) # "
    elseif k == K"'"
        m = position(ps)
        bump(ps, TRIVIA_FLAG) # '
        emit(ps, m, K"error", error="JLX does not support single quotes for string literals, use double quotes instead")
    elseif k == K"{"
        parse_jlx_atom(ps, position(ps))
    elseif k == K"Identifier"
        bump(ps, remap_kind=K"String") # identifier
    else
        m = position(ps)
        bump(ps, TRIVIA_FLAG)
        emit(ps, m, K"error", error="expected string or identifier for JLX attribute value")
    end
end

function parse_jlx_field(ps::ParseState, mark)
    k = peek(ps)
    if k == K"Identifier"
        bump(ps) # name

        if peek(ps) == K"="
            bump(ps, TRIVIA_FLAG) # =
            parse_jlx_attribute(ps)
        end

        emit(ps, mark, K"jlx_property")
    else
        m = position(ps)
        bump(ps, TRIVIA_FLAG)
        emit(ps, m, K"error", error="expected identifier for JLX property")
    end
end

function parse_jlx_body(ps::ParseState, mark)
    delim = peek_raw(ps)
    t = peek(ps)

    if t == K">"
        return ""
    end

    @check t == K"Identifier"
    bump(ps) # name

    if isuppercase(first(delim))
        emit(ps, mark, K"jlx_component")
    else
        emit(ps, mark, K"jlx_tag")
    end

    while true
        t = peek_token(ps)
        k = kind(t)

        if k == K">"
            bump(ps, TRIVIA_FLAG) # >
            break
        elseif k == K"Operator" && peek_raw(ps) == "/"
            bump(ps, TRIVIA_FLAG) # /
            k = peek(ps)
            if k == K">"
                bump(ps, TRIVIA_FLAG) # >
                return nothing
            end

            m = position(ps)
            bump(ps, TRIVIA_FLAG)
            emit(ps, m, K"error", error="/ in JLX tag must be followed by >")
            return nothing
        end

        mark = position(ps)
        parse_jlx_field(ps, mark)
    end

    delim
end

function parse_jlx_closing(ps::ParseState, delim)
    if delim === nothing
        return
    end

    if peek(ps) != K"<"
        m = position(ps)
        emit(ps, m, K"error", error="expected closing JLX tag")
        return
    end

    bump(ps, TRIVIA_FLAG) # <
    k = peek(ps)

    if k != K"Operator" || peek_raw(ps) != "/"
        m = position(ps)
        emit(ps, m, K"error", error="expected '/' when closing JLX tag")
        return
    end

    bump(ps, TRIVIA_FLAG) # /

    if delim != ""
        k = peek(ps)
        if k != K"Identifier" 
            m = position(ps)
            emit(ps, m, K"error", error="expected matching tag when closing JLX tag")
            return
        end

        iden = peek_raw(ps)
        if iden != delim
            m = position(ps)
            emit(ps, m, K"error", error="closing JLX tag does not match opening tag")
            return
        end

        bump(ps, TRIVIA_FLAG) # identifier
        if peek(ps) != K">"
            m = position(ps)
            emit(ps, m, K"error", error="expected '>' to close JLX tag")
            return
        end
    end

    bump(ps, TRIVIA_FLAG) # >
end

function parse_jlx_atom(ps::ParseState, mark)
    @check peek(ps) == K"{"
    bump(ps, TRIVIA_FLAG) # {

    while peek(ps) != K"}" && peek(ps) != K"error"
        if peek(ps) == K"EndMarker"
            m = position(ps)
            emit(ps, m, K"error", error="expected closing '}' for JLX atom")
            return
        end

        parse_expr(ps)
    end

    bump(ps, TRIVIA_FLAG) # }
    emit(ps, mark, K"jlx_atom")
end

function parse_jlx_content(ps::ParseState, mark)
    is_string = peek(ps, 2) == K"String"
    is_singleton = peek(ps, 4) == K"<" && peek(ps, 5) == K"Operator" && peek_raw(ps, 5) == "/"

    if is_string && is_singleton
        bump(ps, TRIVIA_FLAG) # quote
        bump(ps) # content
        bump(ps, TRIVIA_FLAG) # quote
        emit(ps, mark, K"jlx_content")
        return
    end

    while true
        k = peek(ps)

        if k == K"<" || k == K"{" || k == K"error" || k == K"EndMarker"
            break
        elseif k == K"'"
            m = position(ps)
            bump(ps, TRIVIA_FLAG) # '
            emit(ps, m, K"error", error="JLX does not support single quotes in content, consider wrapping in {\"'\"}")
            break
        end

        bump(ps, remap_kind=K"String")
    end

    emit(ps, mark, K"jlx_content")
end

function parse_jlx_expr(ps::ParseState, mark)
    bump(ps, TRIVIA_FLAG) # <
    delim = parse_jlx_body(ps, mark)

    if delim !== nothing
        while true
            k = peek(ps)
            m = position(ps)
            if k == K"EndMarker"
                emit(ps, m, K"error", error="expected closing JLX tag")
                return
            elseif k == K"{"
                parse_jlx_atom(ps, m)
            elseif k == K"<"
                success = parse_jlx(ps, m)

                if !success && peek(ps, 2) == K"Operator" && peek_raw(ps, 2) == "/"
                    break
                elseif !success
                    m = position(ps)
                    bump(ps, TRIVIA_FLAG)
                    emit(ps, m, K"error", error="expected JLX tag, closing tag, or JLX atom")
                end
            else
                parse_jlx_content(ps, m)
            end
        end

        parse_jlx_closing(ps, delim)
    end

    emit(ps, mark, K"jlx")
end

function parse_jlx(ps::ParseState, mark)::Bool
    k2 = peek(ps, 2) # identifier or >
    k3 = peek(ps, 3) # >

    is_simple = k2 == K"Identifier" && k3 == K">"
    is_tagged = k2 == K"Identifier" && k3 == K"Identifier"
    is_short = k2 == K"Identifier"  && k3 == K"Operator" && peek_raw(ps, 3) == "/"

    if is_simple || is_tagged || is_short || k2 == K">"
        ps = jlx_context(ps)
        parse_jlx_expr(ps, mark)
        return true
    end

    return false
end