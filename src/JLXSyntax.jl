__precompile__(true)
module JLXSyntax

# Wrap JuliaSyntax fork
include("../JuliaSyntax/src/JuliaSyntax.jl")
using .JuliaSyntax

function parse!(str::String, file::String)
    Expr(parseall(SyntaxNode, str, filename=file))
end

export parse!

end