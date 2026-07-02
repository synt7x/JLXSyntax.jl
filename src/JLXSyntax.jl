module JLXSyntax

# Wrap JuliaSyntax fork
include("../JuliaSyntax/src/JuliaSyntax.jl")
using .JuliaSyntax

# Parsing.
export parseall, parseatom, parsestmt

# Tokenization
export Token, tokenize, untokenize

export SourceFile

# Expression predicates, kinds and flags
export @K_str, kind

export SyntaxNode

function parse!(str::String, file::String)
    Expr(parseall(SyntaxNode, str, filename=file))
end

export parse!

end