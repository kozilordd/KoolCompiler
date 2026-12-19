#+feature using-stmt
package Kool

import "core:reflect"
import "base:runtime"
import "core:fmt"
import "base:intrinsics"


@(private="file")
Allocator :: runtime.Allocator
@(private="file")
Allocator_Error :: runtime.Allocator_Error

ParsingContext :: struct {
    Allocator : Allocator,
    Current   : Token,
}
Asts :: union {
    ErrorExpr,
    Expr,
    DeclExpr,
    ListExpr,
    CallExpr,
    YankExpr,
    IfExpr,

    MatchExpr,
    MatchArmExpr,
    
    SelectorExpr,
    AssignExpr,
    BinaryExpr,
    UnaryExpr,
    IdentifierExpr,
    LiteralExpr,
    ScopeExpr,
    SpecialValueExpr,
}
Ast :: struct {
    Token   : Token,
    Variant : Asts,
}
Expr :: struct {

}

SelectorExpr  :: struct {
    Target    : Maybe(^Ast),
    Selection : Maybe(^Ast)
}
SpecialValueExpr :: struct {

}
IfExpr :: struct {
    Cond : Maybe(^Ast),
    Body : Maybe(^Ast),
    Else : Maybe(^Ast),
}
//match target {}
//match matches in target {}
MatchExpr :: struct {
    Targets  : Maybe(^Ast),    // match _ in target | match target
    Matches  : Maybe(^Ast),    // match matches in _ 
    Arms     : ListExpr,       // x => y
}
MatchArmExpr :: struct {
    Pattern  : ^Ast,
    Match    : Maybe(^Ast),
}
YankExpr :: struct {
    Value : Maybe(^Ast),
}
UnaryExpr :: struct {
    Operand : Maybe(^Ast),
}
BinaryExpr :: struct {
    Left : ^Ast,
    Right : Maybe(^Ast),
}
AssignExpr :: distinct BinaryExpr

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

AstList :: distinct SmartArray(^Ast, 4)
ScopeExpr :: struct {
    Body : AstList,
}

IdentifierExpr :: struct {}
LiteralExpr :: struct {}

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
/*
skip_whitespace :: proc(tokens : ^[]Token) {
    return
    /*
    LOOP : for token in peek_one(tokens) {
        #partial switch token.Kind {
            case: break LOOP
            case .Whitespace: skip_one(tokens)
        }
    } 
    */
}
*/

skip_newline :: proc(tokens : ^[]Token) {
    LOOP : for token in peek_one(tokens) {
        #partial switch token.Kind {
            case: break LOOP
            case /*.Whitespace,*/ .Newline: skip_one(tokens)
        }
    }
}
parse_iter :: proc(tokens : ^[]Token) -> (^Ast, bool) {
    return parse(tokens).(^Ast)
}
parse :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    skip_newline(tokens)
    //return parse_binary_expr(tokens, 0)
    expr := parse_stmt(tokens)
    if expr != nil do return expr
    return nil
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

parse_list :: proc(tokens : ^[]Token) -> ListExpr{
    skip_newline(tokens)
    list := SmartArray_make(ListExpr)

    listToken : Token
    
    for {
        next, nextOk := parse_single_assign_expr(tokens).?

        if !nextOk do break
        SmartArray_append(&list, next)
        skip_newline(tokens)

        comma, isComma := try_consume(tokens, .Comma).?
        if !isComma do break
    }

    return list
}
parse_expr :: proc(tokens : ^[]Token) -> Maybe(^Ast) 
{
    if brace, isBrace := try_consume(tokens, .LeftBrace).?; isBrace {
        return finish_scope_expr(brace, tokens)
    }

    return parse_single_assign_expr(tokens)
}
parse_list_expr :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    list := SmartArray_make(ListExpr)

    listToken : Token
    
    for {
        next, nextOk := parse_expr(tokens).?

        if !nextOk do break
        SmartArray_append(&list, next)
        skip_newline(tokens)

        comma, isComma := try_consume(tokens, .Comma).?
        if !isComma do break
    }

    return realise_list(listToken, &list)
}

parse_incr_prec :: proc(tokens : ^[]Token, left : ^Ast, prec : int) -> ^Ast {
    skip_newline(tokens)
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

parse_assign_list_stmt :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    skip_newline(tokens)

    needsType := false

    left : ^Ast
    {
        names := SmartArray_make(ListExpr)
        c : Token

        for {
            skip_newline(tokens)

            next, ok := parse_expr(tokens).?
            if !ok do break
            SmartArray_append(&names, next)

            comma, isComma := try_consume(tokens, .Comma).?
            if !isComma do break

            c = comma
        }

        namesExpr, namesValid := realise_list(c, &names).?
        if !namesValid do return nil

        left = namesExpr
    }

    skip_newline(tokens)
    

    colon, isColon := try_consume(tokens, .Colon).?
    
    if isColon {
        needsType = true
        skip_newline(tokens)

        assign, _ :=  peek_one(tokens)
        if assign.Kind == .Assign do left = new_ast(colon, DeclExpr{left, nil})
        else {
            types := SmartArray_make(ListExpr)
            c : Token

            for {
                skip_newline(tokens)

                next, ok := parse_expr(tokens).?
                if !ok do break
                needsType = false
                SmartArray_append(&types, next)

                comma, isComma := try_consume(tokens, .Comma).?
                if !isComma do break

                c = comma
            }

            typesExpr, exists := realise_list(c, &types).?
            //if !typesValid do return nil

            left = new_ast(colon, DeclExpr{left, typesExpr})
        }
    }
    

    skip_newline(tokens)
    if assign, isAssign := try_consume(tokens, .Assign).?;isAssign {
        values := SmartArray_make(ListExpr)
        needsType = false
        c : Token

        for {
            skip_newline(tokens)

            next, ok := parse_expr(tokens).?
            if !ok do break
            SmartArray_append(&values, next)

            comma, isComma := try_consume(tokens, .Comma).?
            if !isComma do break

            c = comma
        }

        valuesExpr, valuesValid := realise_list(c, &values).?
    
        left = new_ast(assign, AssignExpr{left, valuesExpr})
        if !valuesValid do return new_error(left, "Expected a value or a list of values for assignment")
    } else if assign, isConstAssign := try_consume(tokens, .Colon).?;isConstAssign {
        values := SmartArray_make(ListExpr)
        needsType = false
        c : Token

        for {
            skip_newline(tokens)

            next, ok := parse_binary_expr(tokens, 0).?
            if !ok do break
        
            SmartArray_append(&values, next)

            comma, isComma := try_consume(tokens, .Comma).?
            if !isComma do break

            c = comma
        }

        valuesExpr, valuesValid := realise_list(c, &values).?
        
        left = new_ast(assign, BinaryExpr{left, valuesExpr})
        if !valuesValid {
            consume_stmt_end(tokens)
            return new_error(left, "Expected a value or a list of values for assignment")
        }
    }
    consume_stmt_end(tokens)
    if needsType do return new_error(left, "Missing a type/type list in the declaration")
    return left
    
    //return realise_list({Kind =  .Continue}, &list)
}
is_assignment :: proc(token : Token) -> bool {
    #partial switch token.Kind {
        case: 
            return false
        case .Assign,
             .AddAs, .SubAs,
             .MulAs, .DivAs, .ModAs,
             .ShiftLeftAs, .ShiftRightAs, .ShiftRightArAs,
             .RotateLeftAs, .RotateRightAs:
            return true
    }
}
@(require_results)
parse_single_assign_expr :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    skip_newline(tokens)

    left, leftOk := parse_binary_expr(tokens, 0).?
    if !leftOk do return nil

    skip_newline(tokens)
    assign, isAssign := try_consume(tokens, .Assign).?
    if !isAssign do return left
    
    expr := AssignExpr{left, nil}
    right, rightOk := parse_binary_expr(tokens, 0).?
    if !rightOk do return new_error(new_ast(assign, expr), "Expected a value for assignment")
    expr.Right = right
    return new_ast(assign, expr)
}

@(require_results)
parse_stmt :: proc(tokens : ^[]Token) -> (expr : Maybe(^Ast)) {
    if yank, isYank := try_consume(tokens, .Yank).?; isYank {
        return finish_yank_stmt(yank, tokens)
    }
    else if brace, isBrace := try_consume(tokens, .LeftBrace).?; isBrace {
        return finish_scope_expr(brace, tokens)
    }
    else {
        return parse_assign_list_stmt(tokens)
    }
}

@(require_results)
parse_decl_list :: proc(tokens : ^[]Token) -> Maybe(^Ast) {
    return nil
}
@(require_results)
parse_binary_expr :: proc(tokens : ^[]Token, prec : int) -> Maybe(^Ast) {
    skip_newline(tokens)
     
    left, leftOk := parse_call(tokens).?
    if !leftOk {
        errToken, ok := take_one(tokens)
        if !ok do return nil
        return new_error(errToken, fmt.aprintf("Unexpected token: '%v'", errToken.Literal))
    }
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
new_error :: proc{
    new_error_ast,
    //new_error_maybe_ast,
    new_error_token,
}
@(require_results)
new_error_token :: proc(t : Token, message : string) -> (err : ^Ast) {
    err = new(Ast)
    err.Token = t
    err.Variant = ErrorExpr{nil, message}
    return
}
@(require_results)
new_error_maybe_ast :: proc(erronous : Maybe(^Ast), message : string, token : Token) -> (err : ^Ast) {
    err = new(Ast)
    if n, ok := erronous.?;ok do err.Token = n.Token
    else do err.Token = token
    err.Variant = ErrorExpr{erronous, message}
    return
}
new_error_ast :: proc(erronous : ^Ast, message : string, errToken : Maybe(Token) = nil) -> (err : ^Ast) {
    assert(erronous != nil)
    err = new(Ast)
    err.Token = erronous.Token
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
@(require_results)
parse_call :: proc(tokens : ^[]Token) -> Maybe(^Ast) {  
    expr, exprOk := parse_atom(tokens).?
    if !exprOk do return nil

    
    for {
        paren, ok := try_consume(tokens, .LeftParen).?

        if !ok do break
        //DO ARGUMENTS!!!!
        list : ListExpr
        skip_newline(tokens)
        t, _ := peek_one(tokens)
        if t.Kind != .RightParen do list = parse_list(tokens)
        expr = new_ast(paren, CallExpr{expr, list})

        if _, closed := try_consume(tokens, .RightParen).?; !closed {
            err, _ := peek_one(tokens)
            expr = new_error(expr, "Unclosed function call, expected a ')'")
        }
    }
    return expr
}

consume_stmt_end :: proc(tokens : ^[]Token) -> bool {
    token, ok := peek_one(tokens)
    if !ok do return false
    if token.Kind != .Newline && token.Kind != .Semicolon do return false
    skip_one(tokens)
    return true
}

@(require_results)
finish_yank_stmt :: proc(yank : Token, tokens : ^[]Token) -> ^Ast {
    assert(yank.Kind == .Yank)
    value : Maybe(^Ast)
    if !consume_stmt_end(tokens) do value = parse_list_expr(tokens)
    return new_ast(yank, YankExpr{value})
}

finish_scope_expr :: proc(start : Token, tokens : ^[]Token) -> ^Ast {
    body := SmartArray_make(AstList)
    for {
        t, ok := peek_one(tokens)
        if !ok do break
        if t.Kind == .RightBrace {
            skip_one(tokens)
            break
        }

        next, nextOk := parse_stmt(tokens).?
        if nextOk do SmartArray_append(&body, next)
    }
    return new_ast(start, ScopeExpr{body})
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

        }
        case .NumberLiteral, .StringLiteral: {
            skip_one(tokens)
            return new_ast(token, LiteralExpr{})
        }
        case .Selector: {
            skip_one(tokens)
            return new_ast(token, SelectorExpr{nil, parse_atom(tokens)})
        }
        case .Identifier: {
            skip_one(tokens)
            return new_ast(token, IdentifierExpr{})           
        }
        case .True, .False, .Nil: {
            skip_one(tokens)
            return new_ast(token, SpecialValueExpr{})
        }
        case .LeftParen: {
            skip_one(tokens)
            skip_newline(tokens)
            n, ok := parse_list_expr(tokens).?
            if !ok do return new_error(n, "Expected an operand")

            skip_newline(tokens)
            t, _ := take_one(tokens)
            if t.Kind != .RightParen do return new_error(n, fmt.aprintf("Expected a ')', got '%v'"))
            
            //skip_one(tokens)
            return n
        }
        case .Sub,
             .Not: {
            skip_one(tokens)  
            skip_newline(tokens)
            n := parse_binary_expr(tokens, 99999)

            unary := new_ast(token, UnaryExpr{n})
            if n == nil do return new_error(unary, "Expected a right-side operand for a unary operator")

            return unary
        }
        
        case .If: {
            skip_one(tokens)
            expr : IfExpr
            cond, cOk := parse_binary_expr(tokens, 0).?
            if !cOk do return new_error(new_ast(token, expr), "Expected a condition for the if expression")
            expr.Cond = cond

            try_consume(tokens, .Newline)
            if then, isThen := try_consume(tokens, .Then).?; isThen {
                body, hasBody := parse_expr(tokens).?
                if !hasBody do return new_error(new_ast(token, expr), "If expression is missing a body")
                expr.Body = body
            }
            else if brace, isBrace := try_consume(tokens, .LeftBrace).?; isBrace {
                body := finish_scope_expr(brace, tokens)
                expr.Body = body
            }
            else do return new_error(new_ast(token, expr), "If expression is missing a body")

            try_consume(tokens, .Newline)
            if _else, isElse := try_consume(tokens, .Else).?; isElse do expr.Else = parse_expr(tokens)
            return new_ast(token, expr)
        }
        
        case .Match: {
            skip_one(tokens)
            expr : MatchExpr
            list := parse_list_expr(tokens)
            if _in, isIn := try_consume(tokens, .In).?; isIn {
                expr.Matches = list
                                            
                expr.Targets = parse_list_expr(tokens)
            } else do expr.Targets = list

            try_consume(tokens, .Newline)
            scope, isScope := try_consume(tokens, .LeftBrace).?
            if !isScope do return new_error(new_ast(token, expr), "match expression is missing a body")

            arms := SmartArray_make(ListExpr)
            for {
                t, ok := peek_one(tokens)
                if !ok || t.Kind == .RightBrace {
                    skip_one(tokens)
                    break
                }
                
                arm : MatchArmExpr
                
                pattern, patternExists := parse_list_expr(tokens).?
                if !patternExists do pattern = new_error(nil, "Missing pattern")
                
                arm.Pattern = pattern

                try_consume(tokens, .Newline)
                noArmToken := false
                armToken, matchArm := try_consume(tokens, .MatchArm).?
                if !matchArm {
                    noArmToken = true
                }

                match, matchExists := parse_stmt(tokens).?
                if !matchExists do match = new_error(match, "Missing match")
                
                arm.Match = match
                
                expr := new_ast(armToken, arm)
                if !matchArm do expr = new_error(expr, "Expected '=>'")


                SmartArray_append(&arms, expr)
            }
            expr.Arms = arms

            return new_ast(token, expr)
        }
        
    }

    return nil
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