#+feature using-stmt
package Kool

import "core:reflect"
import "base:runtime"
import "core:fmt"



Allocator :: runtime.Allocator
Allocator_Error :: runtime.Allocator_Error

ParsingContext :: struct {
    Allocator : Allocator,
    Current   : Token,
}
Asts :: union {
    ErrorExpr,
    Expr,
    ListExpr,
    UnaryExpr,
    BinaryExpr,
    IdentifierExpr,
    NumberExpr,
}
Ast :: struct {
    Token   : Token,
    Variant : Asts,
}
Expr :: struct {

}
UnaryExpr :: struct {
    Operand : Maybe(^Ast),
}
BinaryExpr :: struct {
    Left : ^Ast,
    Right : Maybe(^Ast),
}
ErrorExpr :: struct {ErronousNode : Maybe(^Ast), Message : string} 
ListExpr :: distinct SmartArray(Maybe(^Ast), 4) 

FnExpr :: struct {
    Params  : ListExpr,
    Returns : ListExpr,
}
FieldExpr :: struct {
    Name, Type : ^Ast
}
StructExpr :: struct {
    Constants : ^Ast,
    Fields : ^Ast,
}
CallExpr :: struct {
    Callee : ^Ast,
    Params : ListExpr,
}
IdentifierExpr :: struct {}
NumberExpr :: struct {}

@(require_results)
take_one :: proc(slice : ^[]$T) -> (T, bool) {
    if len(slice) < 1 do return {}, false
    val := slice[0]
    slice^ = slice[1:]
    return val, true
}
@(require_results)
peek_one :: proc(slice : ^[]$T) -> (T, bool) {
    if len(slice) < 1 do return {}, false
    return slice[0], true
}
skip_one :: proc(slice : ^[]$T) -> bool {
    if len(slice) < 1 do return false
    slice^ = slice[1:]
    return true
}

skip_whitespace_or_newline :: proc(tokens : ^[]Token) {
    LOOP : for token in peek_one(tokens) {
        #partial switch token.Kind {
            case: break LOOP
            case .Whitespace, .Newline: skip_one(tokens)
        }
    }
}
parse_expr_iter :: proc(tokens : ^[]Token) -> (^Ast, bool) {
    return parse_expr(tokens).(^Ast)
}
parse_expr :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    skip_whitespace_or_newline(tokens)
    return parse_list_expr(tokens)
}

parse_list_expr :: proc(tokens : ^[]Token, prec : int = 0) -> Maybe(^Ast) {
    skip_whitespace_or_newline(tokens)

    first : ^Ast
    firstOk : bool
    first, firstOk = parse_binary_expr(tokens, 0).?
    if !firstOk do return nil

    lastComma : Token
    list := SmartArray_make(ListExpr)
    SmartArray_append(&list, first)
    for {
        skip_whitespace_or_newline(tokens)
        t, _ := peek_one(tokens)
        if t.Kind != .Comma {
            node := new(Ast)
            node^ = {lastComma, list}
            return parse_binary_expr(tokens, 0, left = node)
        }
        skip_one(tokens)
        lastComma = t
        
        next, nextOk := parse_binary_expr(tokens, 2).?
        if !nextOk do break 
        
        SmartArray_append(&list, next)
    }

    if SmartArray_len(list) == 1 do return first

    node := new(Ast)
    node^ = {lastComma, list}
    return node
}

parse_incr_prec :: proc(tokens : ^[]Token, left : ^Ast, prec : int) -> ^Ast {
    skip_whitespace_or_newline(tokens)
    if op, opOk := peek_one(tokens); opOk {
        
        nextPrec := op_prec(op)
        //{
        //    precs := [?]int{prec, nextPrec}
        //    fmt.println(precs)
        //}
        if nextPrec <= prec do return left

        skip_one(tokens)
        skip_whitespace_or_newline(tokens)

        right := parse_list_expr(tokens, nextPrec)
        expr := new(Ast)
        expr^ = Ast{op, BinaryExpr{left, right}}
        if right == nil {
            err := new(Ast)
            err^ = Ast{op, ErrorExpr{expr, "Expected a right-side operand for a binary operator"}}
            return err
        }
        
        return expr
    }
    return left
}

parse_binary_expr :: proc(tokens : ^[]Token, prec : int, expected : TokenKind = nil, left : ^Ast = nil) -> Maybe(^Ast) {
    skip_whitespace_or_newline(tokens)
    
    left := left
    leftOk := true
    if left == nil {
        left = new(Ast)
        left, leftOk = parse_atom(tokens, expected).?
    }
    if !leftOk do return nil

    for {
        node := parse_incr_prec(tokens, left, prec)

        if node == left do break
        left = node
    }

    return left
}

/*

1 * 2 + 3

  *
 / \
1   2


1 + 2 * 3
   +
 /   \
1     *
     / \
    2   3

*/

parse_atom :: proc(tokens : ^[]Token, expected : TokenKind = nil) -> Maybe(^Ast) {
    token : Token
    {
        t, ok := take_one(tokens) 
        if !ok do return nil
        token = t
    }
    using node := new(Ast)
    node^ = Ast{token, nil}
    #partial switch token.Kind {
        case: {
            if token.Kind == expected do return nil
            Variant = ErrorExpr{nil, fmt.aprintf("Unexpected token: '%v'", token.Literal)}
        }
        case .DecimalLiteral,
             .IntegerLiteral: Variant = NumberExpr{}
        //case .Comma: return Ast{token, }
        case .Identifier:
        {
            Variant = IdentifierExpr{}
            next, _ := peek_one(tokens)
            if next.Kind == .LeftParen {
                call := new(Ast)

                call^ = {}
            }
        }
        
        case .LeftParen: {
            free(node)

            skip_whitespace_or_newline(tokens)
            n := parse_binary_expr(tokens, 0, .RightParen)
            if n == nil {
                err := new(Ast)
                err^ = {token, ErrorExpr{n, "Expected an operand"}}
                return err
            }
            skip_whitespace_or_newline(tokens)
            t, _ := take_one(tokens)
            if t.Kind != .RightParen {
                err := new(Ast)
                err^ = {token, ErrorExpr{n, "Expected a ')'"}}
                return err
            }
            //skip_one(tokens)
            return n
        }
        case .Sub,
             .Not: {
            free(node)

            unary := new(Ast)
            skip_whitespace_or_newline(tokens)
            n := parse_binary_expr(tokens, 99999, .RightParen)
            unary^ = Ast{token, UnaryExpr{n}}
            if n == nil {
                err := new(Ast)
                err^ = {token, ErrorExpr{unary, "Expected a right-side operand for a unary operator"}}
                return err
            }
            return unary
        }

    }

    return node
}




print_indents :: proc(n : int) {
    for n in 0..<n {
        fmt.print("  ")
    }
}
print_node :: proc(n : Ast) {
    i := 0
    print_node_indent(n, &i)
    fmt.print(flush = true)

}
print_node_indent :: proc(n : Ast, indent : ^int, printIndent : bool = true) {
    p_name_token :: proc(n : Ast) {
        fmt.print(reflect.union_variant_typeid(n.Variant))
        fmt.print("(")
        fmt.print(n.Token.Literal)
        fmt.print(")")
    }
    p_name_token_nl :: proc(n : Ast) {
        fmt.print(reflect.union_variant_typeid(n.Variant))
        fmt.print("(")
        fmt.print(n.Token.Literal)
        fmt.println(")")
    }
    err_nil :: proc() {
        fmt.print("\e[0;31m")
        fmt.println("nil")
        fmt.print("\e[0m")
    }


    #partial switch variant in n.Variant {
        case: p_name_token_nl(n)
        case ErrorExpr: {
            fmt.print("\e[0;31m")
            fmt.print("Error")
            next, ok := variant.ErronousNode.?
            //if !ok {
            fmt.print("(" )
            if !ok {
                fmt.print("\e[0m")
                fmt.print(n.Token.Kind)
                fmt.print(", ")
            }
            fmt.print("\e[0;33m")
            fmt.print(variant.Message)
            fmt.print("\e[0;31m")
            fmt.print(")!")
            fmt.print("\e[0m")

                //return
            //}
            if ok do print_node_indent(next^, indent)
            else do fmt.println()
        }
        case UnaryExpr: {
            p_name_token(n)
            //indent^ += 1
            //print_indents(indent^)
            fmt.print("|> ")
            if n, ok := variant.Operand.?; ok {
                print_node_indent(n^, indent)
            }
            else do err_nil()

            //indent^ -= 1
        }
        case BinaryExpr: {
            p_name_token_nl(n)
            indent^ += 1

            print_indents(indent^)
            print_node_indent(variant.Left^, indent)

            print_indents(indent^)
            if n, ok := variant.Right.?; ok {
                print_node_indent(n^, indent)
            } 
            else do err_nil()

            indent^ -= 1
        }
        case ListExpr: {
            //fmt.println(variant)
            
            p_name_token_nl(n)
            indent^ += 1
            l := variant
            asts := SmartArray_slice(&l)
            //fmt.printfln("%#v", asts)
            
            for a in asts {
                print_indents(indent^)
                if a, ok := a.?; ok {
                    print_node_indent(a^, indent)
                }
                else do err_nil()
            }
            indent^ -= 1
            
        }
    }
}




op_prec :: proc(token : Token) -> int {
    #partial switch token.Kind {
        case: 
            return -1
        case .Assign,
             .AddEq, .SubEq,
             .MulEq, .DivEq, .ModEq,
             .ShiftLeftEq, .ShiftRightEq, .ShiftRightArEq,
             .RotateLeftEq, .RotateRightEq:     
            return 1
        case .Comma:
            return -1
        case .Colon:
            return 3
        case .LogicalOr:
            return 4
        case .LogicalAnd:
            return 5
        case .And, .Or:
            return 6
        case .Add, .Sub:
            return 7
        case .Mul, .Div, .Mod:
            return 8
        case .ShiftLeft, .ShiftRight, .ShiftRightAr,
             .RotateLeft, .RotateRight:
            return 9
        case .Pipe:
            return 10
    }
}