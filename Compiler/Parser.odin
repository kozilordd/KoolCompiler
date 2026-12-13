#+feature using-stmt
package Kool

import "core:reflect"
import "base:runtime"
import "core:fmt"
import "base:intrinsics"



Allocator :: runtime.Allocator
Allocator_Error :: runtime.Allocator_Error

ParsingContext :: struct {
    Allocator : Allocator,
    Current   : Token,
}
Asts :: union {
    ErrorExpr,
    Expr,
    DeclExpr,
    CallExpr,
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
DeclContext :: enum {
    Invalid = 0,
    NameFirst,
    TypeFirst,
}
DeclExpr  :: struct {

    Names : Maybe(^Ast),
    Types : Maybe(^Ast),
}

ErrorExpr :: struct {ErronousNode : Maybe(^Ast), Message : string} 

ListExpr :: distinct SmartArray(^Ast, 4) 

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

try_consume :: proc(slice : ^[]Token, kind : TokenKind) -> Maybe(Token) {
    v, ok := peek_one(slice)
    if !ok do return nil
    else if v.Kind != kind do return nil
    skip_one(slice)
    return v
}

skip_whitespace :: proc(tokens : ^[]Token) {
   LOOP : for token in peek_one(tokens) {
        #partial switch token.Kind {
            case: break LOOP
            case .Whitespace: skip_one(tokens)
        }
    } 
}
skip_whitespace_or_newline :: proc(tokens : ^[]Token) {
    LOOP : for token in peek_one(tokens) {
        #partial switch token.Kind {
            case: break LOOP
            case .Whitespace, .Newline: skip_one(tokens)
        }
    }
}
parse_iter :: proc(tokens : ^[]Token) -> (^Ast, bool) {
    return parse(tokens).(^Ast)
}
parse :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    skip_whitespace_or_newline(tokens)
    //return parse_binary_expr(tokens, 0)
    expr := parse_assign_list_expr(tokens)
    if expr != nil do return expr
    
    errToken, ok := take_one(tokens)
    if !ok do return nil
    return new_error(errToken, nil, fmt.aprintf("Unexpected token: '%v'", errToken.Literal))
}

no_rhs_err :: proc(erronous : ^Ast) -> ^Ast {
    err := new(Ast)
    err^ = Ast{erronous.Token, ErrorExpr{erronous, "Expected a right-side operand for a binary operator"}}
    return err
}

realise_list :: proc(token : Token, list : ^ListExpr) -> Maybe(^Ast) {
    if SmartArray_len(list^) == 1 {
        defer SmartArray_delete(list)
        return SmartArray_slice(list)[0]
    }
    
    if SmartArray_len(list^) <= 0 {
        defer SmartArray_delete(list)
        return nil
    }

    listExpr := new_ast(token, list^)
    return listExpr
}

parse_list_expr :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    skip_whitespace_or_newline(tokens)

    listPrec :: 0

    first, firstOk := parse_binary_expr(tokens, listPrec).?
    if !firstOk do return nil

    list := SmartArray_make(ListExpr)
    SmartArray_append(&list, first)

    listToken : Token
    
    for {
        skip_whitespace_or_newline(tokens)
        op, _ := peek_one(tokens)

        newPrec := op_prec(op.Kind)
        if newPrec < listPrec {
            
            l, ok := realise_list(listToken, &list).?
            if !ok do panic("FUCKK")

            return parse_incr_prec(tokens, l, newPrec)
        }
        else {
            listToken = op
            skip_one(tokens)
            next, ok := parse_binary_expr(tokens, listPrec).(^Ast)
            if ok do SmartArray_append(&list, next)
        }
    }

    return realise_list(listToken, &list)
}

parse_incr_prec :: proc(tokens : ^[]Token, left : ^Ast, prec : int) -> ^Ast {
    skip_whitespace_or_newline(tokens)
    if op, opOk := peek_one(tokens); opOk {
        
        nextPrec := op_prec(op.Kind)
       



        if nextPrec <= prec do return left        
        skip_one(tokens)
        
        
        right := parse_binary_expr(tokens, nextPrec)
        expr := new_ast(op, BinaryExpr{left, right})
        if right == nil do return no_rhs_err(expr)
        
        return expr
    }
    return left
}

parse_assign_list_expr :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    skip_whitespace_or_newline(tokens)

    needsType := false

    left : ^Ast
    {
        names := SmartArray_make(ListExpr)
        c : Token

        for {
            skip_whitespace_or_newline(tokens)

            next, ok := parse_binary_expr(tokens, 0).?
            if !ok do break
            SmartArray_append(&names, next)

            skip_whitespace(tokens)
            comma, isComma := try_consume(tokens, .Comma).?
            if !isComma do break

            c = comma
        }

        namesExpr, namesValid := realise_list(c, &names).?
        if !namesValid do return nil

        left = namesExpr
    }

    skip_whitespace_or_newline(tokens)
    

    colon, isColon := try_consume(tokens, .Colon).?
    
    if isColon {
        needsType = true
        skip_whitespace_or_newline(tokens)

        assign, _ :=  peek_one(tokens)
        if assign.Kind == .Assign do left = new_ast(colon, DeclExpr{left, nil})
        else {
            types := SmartArray_make(ListExpr)
            c : Token

            for {
                skip_whitespace_or_newline(tokens)

                next, ok := parse_binary_expr(tokens, 0).?
                if !ok do break
                needsType = false
                SmartArray_append(&types, next)

                skip_whitespace(tokens)
                comma, isComma := try_consume(tokens, .Comma).?
                if !isComma do break

                c = comma
            }

            typesExpr, exists := realise_list(c, &types).?
            //if !typesValid do return nil

            left = new_ast(colon, DeclExpr{left, typesExpr})
        }
    }
    

    skip_whitespace_or_newline(tokens)
    if assign, isAssign := try_consume(tokens, .Assign).?;isAssign {
        values := SmartArray_make(ListExpr)
        needsType = false
        c : Token

        for {
            skip_whitespace_or_newline(tokens)

            next, ok := parse_binary_expr(tokens, 0).?
            if !ok do break
            SmartArray_append(&values, next)

            skip_whitespace(tokens)
            comma, isComma := try_consume(tokens, .Comma).?
            if !isComma do break

            c = comma
        }

        valuesExpr, valuesValid := realise_list(c, &values).?
    
        left = new_ast(assign, BinaryExpr{left, valuesExpr})
        if !valuesValid do return new_error(assign, left, "Expected a value or a list of values for assignment")
    } else if assign, isConstAssign := try_consume(tokens, .Colon).?;isConstAssign {
        values := SmartArray_make(ListExpr)
        needsType = false
        c : Token

        for {
            skip_whitespace_or_newline(tokens)

            next, ok := parse_binary_expr(tokens, 0).?
            if !ok do break
        
            SmartArray_append(&values, next)

            skip_whitespace(tokens)
            comma, isComma := try_consume(tokens, .Comma).?
            if !isComma do break

            c = comma
        }

        valuesExpr, valuesValid := realise_list(c, &values).?
        
        left = new_ast(assign, BinaryExpr{left, valuesExpr})
        if !valuesValid do return new_error(assign, left, "Expected a value or a list of values for assignment")
    }

    if needsType do return new_error(colon, left, "Missing a type/type list in the declaration")
    return left
    
    //return realise_list({Kind =  .Continue}, &list)
}
is_assignment :: proc(token : Token) -> bool {
    return false
}
parse_single_assign_expr :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    skip_whitespace_or_newline(tokens)

    left, leftOk := parse_binary_expr(tokens, 0).?
    if !leftOk do return nil

    skip_whitespace_or_newline(tokens)
    try_consume(tokens, .Assign)

    return nil
}

stmt_end :: proc(tokens : ^[]Token) -> (inserted : bool) {
    skip_whitespace(tokens)
    t, _ := peek_one(tokens)
    #partial switch t.Kind {
        case: 
            return false
        case .Newline, .Semicolon:
            skip_one(tokens)
            return true
    }
}

parse_stmt :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    first := parse_binary_expr(tokens, 0)
        return nil

}

parse_decl_list :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    return nil
}
parse_binary_expr :: proc(tokens : ^[]Token, prec : int) -> Maybe(^Ast) {
    skip_whitespace_or_newline(tokens)
     
    left, leftOk := parse_call(tokens).?
    if !leftOk do return nil
    for {
        node := parse_incr_prec(tokens, left, prec)

        if node == left do break
        left = node
    } 

    return left
}

/*



a, b, c, d = 1, 2, 3, 4

   [a, 




      =
   /     \
  ,       ,
[a,b]   [1,2]


*/
@(require_results)
new_error :: proc(token : Token, erronous : Maybe(^Ast), message : string) -> (err : ^Ast) {
    err = new(Ast)
    err.Token = token
    err.Variant = ErrorExpr{erronous, message}
    return
}
@(require_results)
new_ast :: proc(token : Token, with : $T) -> (^Ast) where intrinsics.type_is_variant_of(Asts, T) {
    a := new(Ast)
    a.Token = token
    a.Variant = with
    return a
}

parse_call :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    
    expr, exprOk := parse_atom(tokens).?
    if !exprOk do return nil

    
    for {
        skip_whitespace(tokens)
        paren, ok := try_consume(tokens, .LeftParen).?

        if !ok do break
        //DO ARGUMENTS!!!!
        expr = new_ast(paren, CallExpr{expr, {}})

        if _, closed := try_consume(tokens, .RightParen).?; !closed {
            err, _ := peek_one(tokens)
            expr = new_error(err, expr, "Expected a ')'")
        }
    }
    return expr
}

@(require_results)
parse_atom :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    token : Token
    {
        t, ok := peek_one(tokens) 
        if !ok do return nil
        token = t
    }
    #partial switch token.Kind {
        case: {
            //if token.Kind == expected do return nil
            //return nil
            //return new_error(token, nil, fmt.aprintf("Unexpected token: '%v'", token.Literal))
        }


        case .NumberLiteral: {
            skip_one(tokens)
            return new_ast(token, NumberExpr{})
        }
        case .Identifier:
        {
            skip_one(tokens)
            return new_ast(token, IdentifierExpr{})           
        }
        
        case .LeftParen: {
            skip_one(tokens)
            skip_whitespace_or_newline(tokens)
            n := parse_binary_expr(tokens, 0)
            if n == nil do return new_error(token, n, "Expected an operand")

            skip_whitespace_or_newline(tokens)
            t, _ := take_one(tokens)
            if t.Kind != .RightParen do return new_error(token, n, "Expected a ')'")
            
            //skip_one(tokens)
            return n
        }
        case .Sub,
             .Not: {
            skip_one(tokens)  
            skip_whitespace_or_newline(tokens)
            n := parse_binary_expr(tokens, 99999)

            unary := new_ast(token, UnaryExpr{n})
            if n == nil do return new_error(token, unary, "Expected a right-side operand for a unary operator")

            return unary
        }

    }

    return nil
}



print_indents :: proc(n : int) {
    for n in 0..<n {
        fmt.print("  ")
    }
}
print_node :: proc {
    print_node_indent,
    print_node_default,
}
print_node_default :: proc(n : Ast) {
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

    p_name_nl :: proc(n : Ast) {
        fmt.println(reflect.union_variant_typeid(n.Variant))
    }

    err_nil :: proc() {
        fmt.print("\e[0;31m")
        fmt.println("nil")
        fmt.print("\e[0m")
    }

    print_msg :: proc(msg : string)
    {
        fmt.print("\e[0;33m")
        fmt.println(msg)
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
            if ok do print_node(next^, indent)
            else do fmt.println()
        }
        case UnaryExpr: {
            p_name_token(n)
            //indent^ += 1
            //print_indents(indent^)
            fmt.print("|> ")
            if n, ok := variant.Operand.?; ok {
                print_node(n^, indent)
            }
            else do err_nil()

            //indent^ -= 1
        }
        case BinaryExpr: {
            p_name_token_nl(n)
            indent^ += 1

            print_indents(indent^)
            print_node(variant.Left^, indent)

            print_indents(indent^)
            if n, ok := variant.Right.?; ok {
                print_node(n^, indent)
            } 
            else do err_nil()

            indent^ -= 1
        }
        case DeclExpr: {
            p_name_token_nl(n)
            indent^ += 1

            print_indents(indent^)
            if n, ok := variant.Names.?; ok {
                print_node(n^, indent)
            }
            else do print_msg("anonymous")

            print_indents(indent^)
            if n, ok := variant.Types.?; ok {
                print_node(n^, indent)
            } 
            else do print_msg("untyped")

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
                //if a, ok := a.?; ok {
                    print_node(a^, indent)
                //}
                //else do err_nil()
            }
            indent^ -= 1       
        }
        case CallExpr: {
            p_name_nl(n)
            
            indent^ += 1
            print_indents(indent^)
            print_node(variant.Callee^, indent)
            print_indents(indent^)

            fmt.print("\e[0;33m")
            fmt.print("Params not implemented")
            fmt.println("\e[0m")
            indent^ -= 1
        }
    }
}



op_prec :: proc(kind : TokenKind) -> int {
    #partial switch kind {
        case: 
            return -1
        case .Assign,
             .AddAs, .SubAs,
             .MulAs, .DivAs, .ModAs,
             .ShiftLeftAs, .ShiftRightAs, .ShiftRightArAs,
             .RotateLeftAs, .RotateRightAs:     
            return -1
        case .Comma:
            return -1
        case .Colon:
            return -1
        case .Lesser,   .Greater,
             .LesserEq, .GreaterEq, .Equal, .NotEq:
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