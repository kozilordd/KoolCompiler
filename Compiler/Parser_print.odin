package Kool

import "core:fmt"
import "core:reflect"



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

    p_name :: proc(n : Ast) {
        fmt.print(reflect.union_variant_typeid(n.Variant))
    }
    
    err_nil :: proc() {
        fmt.print("\e[0;31m")
        fmt.println("nil")
        fmt.print("\e[0m")
    }
    print_node_or_nil :: proc(node : Maybe(^Ast), indent : ^int) {
        switch n in node {
            case nil: err_nil()
            case ^Ast: print_node(n^, indent)
        }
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

            if ok do print_node(next^, indent)
            else do fmt.println()
        }
        case UnaryExpr: {
            p_name_token(n)
            fmt.print("|> ")
            if n, ok := variant.Operand.?; ok {
                print_node(n^, indent)
            }
            else do err_nil()
        }
        case YankExpr: {
            p_name(n)    
            if n, ok := variant.Value.?; ok {
                fmt.print(" <| ")
                print_node(n^, indent)
            } else do fmt.println()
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
        case AssignExpr: {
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
            p_name_token_nl(n)
            indent^ += 1
            l := variant
            asts := SmartArray_slice(&l)

            for a in asts {
                print_indents(indent^)
                print_node(a^, indent)
            }
            indent^ -= 1
        }
        case CallExpr: {
            p_name(n)
            fmt.print("(")
            params := variant.Params
            if SmartArray_len(params) <= 0 do fmt.println(")")
            else {
                fmt.println()
                s := SmartArray_slice(&params)
                indent^ += 2

                for param in s {
                    print_indents(indent^)
                    print_node(param^, indent)
                }

                indent^ -= 1
                print_indents(indent^)
                fmt.println(")")
                indent^ -= 1
            }
            indent^ += 1

            print_indents(indent^)
            print_node(variant.Callee^, indent)

            indent^ -= 1
        }
        case ScopeExpr: {
            p_name(n)
            fmt.print("{")
            body := variant.Body
            if SmartArray_len(body) <= 0 do fmt.println("}")
            else {
                fmt.println()
                s := SmartArray_slice(&body)
                indent^ += 1

                for body in s {
                    print_indents(indent^)
                    print_node(body^, indent)
                }

                indent^ -= 1
                print_indents(indent^)
                fmt.println("}")
            }
        }
        case IfExpr: {
            p_name_nl(n)
            indent^ += 1
            print_indents(indent^)
            fmt.print("Cond: ")
            //print_indents(indent^)
            print_node_or_nil(variant.Cond, indent)

            print_indents(indent^)
            print_node_or_nil(variant.Body, indent)

            if _else, ok := variant.Else.?; ok {
                print_indents(indent^)
                fmt.print("Else: ")
                print_node(_else^, indent)
            }
            indent^ -= 1
        }
    
        case MatchExpr: {
            p_name_nl(n)
            indent^ += 1
            if matches, isMatches := variant.Matches.?; isMatches {
                print_indents(indent^)
                print_node(matches^, indent)
                print_indents(indent^)
                fmt.print("In: ")
                print_node_or_nil(variant.Targets, indent)           
            }
            else {
                print_indents(indent^)
                print_node_or_nil(variant.Targets, indent)
            }

            print_indents(indent^)
            _arms := variant.Arms
            arms := SmartArray_slice(&_arms)

            if len(arms) <= 0 do fmt.println("{}")
            else {
                fmt.println("{")
                indent^ += 1
                _arms := variant.Arms
                arms := SmartArray_slice(&_arms)
                for arm in arms {
                    print_indents(indent^)
                    print_node(arm^, indent)
                }
                indent^ -= 1
                print_indents(indent^)
                fmt.println("}")
            }     
        }
        case MatchArmExpr: {
            print_node_or_nil(variant.Pattern, indent)
            print_indents(indent^)
            fmt.print(" => ")
            print_node_or_nil(variant.Match, indent)
        }
    }
}
