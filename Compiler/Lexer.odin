#+feature using-stmt
package Kool

import "core:io"
import "core:fmt"
import str "core:strings"
import "base:runtime"

TokenKind :: enum(i16)
{
    None,
    Identifier,
    Directive,
    //Grammar
    LeftParen,     //(
    RightParen,    //)
    LeftBrace,     //{
    RightBrace,    //}
    LeftBracket,   //[
    RightBracket,  //]
    Colon,         //:
    Semicolon,     //;
    Selector,      //.
    Comma,         //,
    Arrow,         //->
    Template,      //!<
    MatchArm,      //=>
    //Whitespace,    //Tab or space
    Newline,       //\n, used for semicolon insertion

    StringLiteral,
    NumberLiteral,

    //Keywords
    If,
    Then,
    Else,
    For,
    Is,
    In,
    Do,
    Continue,
    Break,
    Match,

    Struct,
    Fn,
    Union,

    Nil,
    True,
    False,

    Discard, //_
    //Operators
    Assign,

    Destructure,

    Add,
    AddAs,
    Sub,
    SubAs,
    Mul,
    MulAs,
    Div,
    DivAs,
    Mod,
    ModAs,

    ShiftLeft,
    ShiftLeftAs,
    RotateLeft,
    RotateLeftAs,

    ShiftRight,
    ShiftRightAs,
    ShiftRightAr,
    ShiftRightArAs,
    RotateRight,
    RotateRightAs,


    And,
    AndAs,
    LogicalAnd,
    Or,
    OrAs,
    LogicalOr,

    Ptr,

    Greater,
    Lesser,
    GreaterEq,
    LesserEq,
    Equal,
    NotEq,
    Not,

    Dollar,
    Pipe,
    Yank,

    Bass,
    Clef,
    Treble,

    Freeze,
}
TokenPosition :: struct
{
    Column, Line : i32,
}
Token :: struct
{
    Kind           : TokenKind,
    using Position : TokenPosition, 
    Literal        : string, //Literals in their parsed form, so ("AB\\CD") becomes (AB\CD)
    Error          : Maybe(string), //Optional error message if the tokenizing fails
}

LexingContext :: struct {
    FileName : string,
    using Position : TokenPosition,
    Input    : io.Reader,
    Current  : rune,
    CurrentString : str.Builder,
    Intern   : str.Intern,
    Finished : bool,
}
match_keyword :: proc(t : ^Token) {
    using t
    switch Literal {
        case "if":       Kind = .If
        case "then":     Kind = .Then
        case "else":     Kind = .Else
        case "for":      Kind = .For
        case "is":       Kind = .Is
        case "in":       Kind = .In
        case "do":       Kind = .Do
        case "continue": Kind = .Continue
        case "break":    Kind = .Break
        case "match":    Kind = .Match
        case "struct":   Kind = .Struct
        case "fn":       Kind = .Fn
        case "union":    Kind = .Union
        case "nil":      Kind = .Nil
        case "true":     Kind = .True
        case "false":    Kind = .False
        case "_":        Kind = .Discard
        case:            
    }
    return
}
is_whitespace :: proc(r : rune) -> bool {
    switch r {
        case '\t': return true
        case '\r': return true
        case ' ':  return true
        case:      return false
    }
}
is_whitespace_or_newline :: proc(r : rune) -> bool {
   switch r {
        case '\n': return true
        case '\t': return true
        case '\r': return true
        case ' ':  return true
        case:      return false
    }
}
ctx_next :: proc(ctx : ^LexingContext) -> bool {
    for 
    {
        curr, _, err := io.read_rune(ctx.Input)
        if err != nil || curr == 0 {
            ctx.Current = 0
            //fmt.println(err)
            return false
        }
        if curr == '\n' do ctx.Line += 1
        else            do ctx.Column += 1

        ctx.Current = curr
        return true    
    }
}

lex_symbol :: proc(ctx : ^LexingContext) -> Maybe(Token) {
    token := Token{}
    token.Position = ctx.Position

    switch ctx.Current {
        //Simple cases
        case '$': token.Kind = .Dollar;          token.Literal = "$"; ctx_next(ctx)

        case '(': token.Kind = .LeftParen;       token.Literal = "("; ctx_next(ctx)
        case ')': token.Kind = .RightParen;      token.Literal = ")"; ctx_next(ctx)
        case '{': token.Kind = .LeftBrace;       token.Literal = "{"; ctx_next(ctx)
        case '}': token.Kind = .RightBrace;      token.Literal = "}"; ctx_next(ctx)
        case '[': token.Kind = .LeftBracket;     token.Literal = "["; ctx_next(ctx)
        case ']': token.Kind = .RightBracket;    token.Literal = "]"; ctx_next(ctx)

        case ',': token.Kind = .Comma;           token.Literal = ","; ctx_next(ctx)
        //case '.': token.Kind = .Selector;        token.Literal = "."; ctx_next(ctx)
        case ':': token.Kind = .Colon;           token.Literal = ":"; ctx_next(ctx)
        case ';': token.Kind = .Semicolon;       token.Literal = ";"; ctx_next(ctx)

        case '¶': token.Kind = .LeftBrace;       token.Literal = "¶"; ctx_next(ctx)
        case '⁋': token.Kind = .RightBrace;      token.Literal = "⁋"; ctx_next(ctx)
        case '𝄞': token.Kind = .Treble;          token.Literal = "𝄞"; ctx_next(ctx)
        case '𝄡': token.Kind = .Clef;            token.Literal = "𝄡"; ctx_next(ctx)
        case '𝄢': token.Kind = .Bass;            token.Literal = "𝄢"; ctx_next(ctx)

        
        //Complex cases
        case '!': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Not;      token.Literal = "!"
                case '=': token.Kind = .NotEq;    token.Literal = "!="; ctx_next(ctx)
                case '<': token.Kind = .Template; token.Literal = "!<"; ctx_next(ctx)
            }      
        case '=': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Assign;     token.Literal = "="
                case '=': token.Kind = .Equal;      token.Literal = "=="; ctx_next(ctx)
                case '>': token.Kind = .MatchArm;   token.Literal = "=>"; ctx_next(ctx)
            } 
        case '<': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Lesser;    token.Literal = "<"
                case '|': token.Kind = .Yank;      token.Literal = "<|"; ctx_next(ctx)
                case '=': token.Kind = .LesserEq;  token.Literal = "<="; ctx_next(ctx)
                case '<': 
                    ctx_next(ctx)
                    switch ctx.Current {
                        case:     token.Kind = .ShiftLeft;   token.Literal = "<<"  
                        case '=': token.Kind = .ShiftLeftAs; token.Literal = "<<="; ctx_next(ctx)
                        case '%':
                            ctx_next(ctx)
                            switch ctx.Current {
                                case:     token.Kind = .RotateLeft;   token.Literal = "<<%"
                                case '=': token.Kind = .RotateLeftAs; token.Literal = "<<%="; ctx_next(ctx)
                            }                   
                    }
            }   
        case '>': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Greater;    token.Literal = ">"
                case '=': token.Kind = .GreaterEq;  token.Literal = ">="; ctx_next(ctx)
                case '>': 
                    ctx_next(ctx)
                    switch ctx.Current {
                        case:     token.Kind = .ShiftRight;   token.Literal = ">>"  
                        case '=': token.Kind = .ShiftRightAs; token.Literal = ">>="; ctx_next(ctx)
                        case '>':
                            ctx_next(ctx)
                            switch ctx.Current {
                                case:     token.Kind = .ShiftRightAr;   token.Literal = ">>>"
                                case '=': token.Kind = .ShiftRightArAs; token.Literal = ">>>="; ctx_next(ctx)
                            }                  
                        case '%':
                            ctx_next(ctx)
                            switch ctx.Current {
                                case:     token.Kind = .RotateRight;   token.Literal = ">>%"
                                case '=': token.Kind = .RotateRightAs; token.Literal = ">>%="; ctx_next(ctx)
                            }  
                    }
            }         
        case '+': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Add;   token.Literal = "+"
                case '=': token.Kind = .AddAs; token.Literal = "+="; ctx_next(ctx)
            }       
        case '-': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Sub;   token.Literal = "-"
                case '=': token.Kind = .SubAs; token.Literal = "-="; ctx_next(ctx)
                case '>': token.Kind = .Arrow; token.Literal = "->"; ctx_next(ctx)
            }      
        case '*': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Mul;   token.Literal = "*"
                case '=': token.Kind = .MulAs; token.Literal = "*="; ctx_next(ctx)
                case '*': token.Kind = .Destructure; token.Literal = "**"; ctx_next(ctx)
            }      
        case '/': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Div;   token.Literal = "/"
                case '=': token.Kind = .DivAs; token.Literal = "/="; ctx_next(ctx)
                case '\\': token.Kind = .Freeze; token.Literal = "/\\"; ctx_next(ctx)
            }      
        case '%': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Mod;   token.Literal = "%"
                case '=': token.Kind = .ModAs; token.Literal = "%="; ctx_next(ctx)
            }      
        //bitwise ops
        case '|': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .Or;        token.Literal = "|"
                case '=': token.Kind = .OrAs;      token.Literal = "|="; ctx_next(ctx)
                case '>': token.Kind = .Pipe;      token.Literal = "|>"; ctx_next(ctx)
                case '|': token.Kind = .LogicalOr; token.Literal = "||"; ctx_next(ctx)
            }
        case '&': 
            ctx_next(ctx)
            switch ctx.Current {
                case:     token.Kind = .And;        token.Literal = "&"
                case '=': token.Kind = .AndAs;      token.Literal = "&="; ctx_next(ctx)
                case '&': token.Kind = .LogicalAnd; token.Literal = "&&"; ctx_next(ctx)
            }
        case: {
            return nil
        }
    }
    interned, err := str.intern_get(&ctx.Intern, token.Literal)
    if err != nil do panic("FUCKKKKKKK")
    token.Literal = interned
    return token
}
is_legal_literal_rune :: proc(r : rune) -> bool {
    switch r
    {
        case '!', '|', '&', '~',
             '=', '<', '>',
             '+', '-', '*', '/', '%',
             '$', '^', '@', '#',
             '(', ')', '{', '}', '[', ']',
             ',', '.', '`', '?',
             ':', ';',
             '\\', '¶','⁋', 
             '𝄞', '𝄢', '𝄡': 
              return false
        case: return true
            
    }
}
is_digit :: proc(r : rune) -> bool {
    _ = "abcd"
    switch r {
        case:           return false
        case '0'..='9': return true
    }
}
lex_begin :: proc(ctx : ^LexingContext) {
    for {
        if !ctx_next(ctx) do break
        if !is_whitespace_or_newline(ctx.Current) do break
    }
}

lex_iterate :: proc(ctx : ^LexingContext) -> (Token, bool) {
    return lex(ctx).(Token)
}

lex_number :: proc(ctx : ^LexingContext, token : ^Token, isDecimal : bool) {
    isDecimal := isDecimal
    for {
        _, err := str.write_rune(&ctx.CurrentString, ctx.Current)
        if err != nil do panic("FUCKKK")

        if !ctx_next(ctx) do break
        if is_whitespace_or_newline(ctx.Current) do break
        if ctx.Current == '.' {
            if isDecimal do break
            else do isDecimal = true
        }
        else if !is_digit(ctx.Current) && ctx.Current != '_' do break
    }

    s, err := ctx_finish_literal(ctx)
    token.Literal = s
    if err != nil do panic("BAD")
}

lex_identifier :: proc(ctx : ^LexingContext, token : ^Token) {
    for {
        _, err := str.write_rune(&ctx.CurrentString, ctx.Current)
        if err != nil {
            token.Error = "Some error occured"
            break
        }
        if !ctx_next(ctx) do break
        if is_whitespace_or_newline(ctx.Current) do break
        if !is_legal_literal_rune(ctx.Current) do break
    }
    s, err := ctx_finish_literal(ctx)
    token.Literal = s
    //match_keyword(&token)
    if err != nil do panic("BAD")
}
lex :: proc(ctx : ^LexingContext) -> Maybe(Token) { 
    if ctx.Current == 0 do return nil
    if ctx.Current == '\n' {
        ctx_next(ctx)
        return Token {
            Position = ctx.Position,
            Kind     = .Newline,
            Literal = "\n",
        }
    }
    if ctx.Current == '\r' {
        ctx_next(ctx)
        if ctx.Current == '\n' {
             ctx_next(ctx)

            return Token {
                Position = ctx.Position,
                Kind     = .Newline,
                Literal = "\r\n",
            }
        }
        return Token {
            Position = ctx.Position,
            Kind     = .Newline,
            Literal = "\r",
        }
    }
    if is_whitespace(ctx.Current) {
        //token := Token{
        //    Position = ctx.Position,
        //    Kind     = .Whitespace,
        //}
        for {
            //_, err := str.write_rune(&ctx.CurrentString, ctx.Current)
            if !ctx_next(ctx) do break
            if !is_whitespace(ctx.Current) do break
        }
        //s, err := ctx_finish_literal(ctx)
        //token.Literal = s
        //return token
    }
    token := Token {
        Position = ctx.Position
    }
    if ctx.Current == '"' {
        for {
            if !ctx_next(ctx) do break
            if ctx.Current == '"' {
                ctx_next(ctx)
                break
            }
            _, err := str.write_rune(&ctx.CurrentString, ctx.Current)
        }
        token.Kind = .StringLiteral

        s, err := ctx_finish_literal(ctx)
        token.Literal = s

        if err != nil do panic("BAD!!!!")

        return token
    }

    if is_digit(ctx.Current) {
        token.Kind = .NumberLiteral
        
        lex_number(ctx, &token, false)
        return token
    }

    if ctx.Current == '.' {
        if !ctx_next(ctx) || is_whitespace_or_newline(ctx.Current){
            token.Kind = .Selector; token.Literal = ""; token.Error = "Invalid"
            return token
        }

        if is_digit(ctx.Current) {
            token.Kind = .NumberLiteral
            _, err := str.write_rune(&ctx.CurrentString, '.')
            if err != nil {
                token.Error = "Some error occured"
            }
            lex_number(ctx, &token, true)
            return token
        }
        if is_legal_literal_rune(ctx.Current) {
            token.Kind = .Selector
            lex_identifier(ctx, &token)
            return token
        } else {
            token.Kind = .Selector
            token.Error = "Invalid"
            token.Literal = ""
            return token
        }
    }

    if is_legal_literal_rune(ctx.Current) || ctx.Current == '#' {
        token.Kind = .Identifier

        if ctx.Current == '#' do token.Kind = .Directive
    
        lex_identifier(ctx, &token)
        match_keyword(&token)
        return token
    }

    return lex_symbol(ctx)
}

ctx_finish_literal :: proc(ctx : ^LexingContext) -> (string, runtime.Allocator_Error) {
    st := str.to_string(ctx.CurrentString)
    s, err := str.intern_get(&ctx.Intern, st)
    str.builder_reset(&ctx.CurrentString)
    return s, err
}