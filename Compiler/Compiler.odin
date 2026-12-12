package Kool

import "core:fmt"
import str "core:strings"
import "core:os"
import "core:io"
import "base:runtime"




print_toggles :: proc() {
    toggles : []string = {"print_lexing", "print_parsing"}
    //fmt.println("TEST")
    fmt.printfln("Here's a list of available toggles:\n%v", toggles)
}

/*
@init
setup_fmt :: proc "contextless" ()
{
    context = runtime.default_context()
    @static formatters : map[typeid]fmt.User_Formatter
    formatters = make_map(map[typeid]fmt.User_Formatter)
    fmt.set_user_formatters(&formatters)

    fmt.register_user_formatter(str.Intern_Entry, InternEntry_format)
}
*/
ReplSignal :: enum
{
    None,
    Quit,
    Recompile,
}
@(export)
write_lexeme :: proc(l : Token, writer : io.Writer, format : string = "%v") -> (n : int, err : io.Error) {
    output := fmt.aprintf(format, l)
    defer delete(output)
    return io.write_string(writer, output)
}
ReplSwitches :: map[string]struct{}

toggle_switch :: proc(switches : ^ReplSwitches, s : string, alloc : runtime.Allocator) {
    if s in switches {
            key, _ := delete_key(switches, s)
            delete(key, alloc)
        }
        else {
            s := str.clone(s, alloc)
            switches[s] = {}
        }
}
ReplSignature :: proc(switches : ^ReplSwitches) -> ReplSignal
@(export)
repl : ReplSignature : proc(switches : ^ReplSwitches) -> ReplSignal
{   
    persistentAlloc := context.allocator
    context.allocator = context.temp_allocator
    if "not_first_run" not_in switches {
        toggle_switch(switches, "not_first_run", persistentAlloc)
        print_toggles()
        fmt.println("If you ever wish to print the list again, invoke the #TOGGLES command")
    }
    buf := [256]byte{}
    //FIX: Need to handle errors here
    n, err := os.read(os.stdin, buf[:])

    text := string(buf[:n])        
    
    lexCtx := LexingContext{Line = 1, Column = 0}

    {
        reader : str.Reader
        str.reader_init(&reader, text)
        lexCtx.Input = str.reader_to_stream(&reader)
        str.intern_init(&lexCtx.Intern)
    }

    
    if str.has_prefix(text, "#GIGACHAD") 
    {
        fmt.println(GIGACHAD)
        return .None
    }
        
    //NOTE: Put the REPL functions handling in a function? 
    if str.has_prefix(text, "#STOP") 
    {
        fmt.println("Stopping the compiler loop...")
        return .Quit
    }
    
    if str.has_prefix(text, "#FILE")
    {
        s := str.trim_prefix(text, "#FILE ")
        s = str.trim_space(s)
        
        file, err := os.open(s, {.Read})
        if err != nil
        {
            fmt.println("Could not open file.")
            return .None
        }
        lexCtx.Input = io.to_reader(os.to_stream(file))
        //fmt.printf("\\\\Printing the file %s\n", s)
        //fmt.println(string(file))
        //fmt.print("\\\\File end\n")
        //text = string(file)
    }
    if str.has_prefix(text, "#SAMPLE")
    {
        s := str.trim_prefix(text, "#SAMPLE ")
        s = str.trim_space(s)
        dir, osErr := os.get_working_directory(context.temp_allocator)
        if osErr != nil {
            fmt.printfln("Error while opening a file: %v", osErr)
            return .None
        }

        stringss := []string{dir, "/Samples/", s, ".kool"}
        target, concatErr := str.concatenate(stringss, context.temp_allocator)
        if concatErr != nil {
            fmt.printfln("Error while opening a file: %v", concatErr)
            return .None
        }
        file, err := os.open(target, {.Read})
        if err != nil
        {
            fmt.println("Could not open file.")
            return .None
        }
        lexCtx.Input = io.to_reader(os.to_stream(file))
    }

    if str.has_prefix(text, "#COMPILE") || str.has_prefix(text, "#COMP")
    {
        return .Recompile
    }
    if str.has_prefix(text, "#PANIC")
    {
        panic("Invoked a panic!")
    }
    if str.has_prefix(text, "#TOGGLES") {
        print_toggles()
        return .None
    }
    else if str.has_prefix(text, "#TOGGLE") {
        s := str.trim_prefix(text, "#TOGGLE ")
        s = str.trim_space(s)

        toggle_switch(switches, s, persistentAlloc)        

        return .None
    }
    
    
    //fmt.println(switches)
    lex_begin(&lexCtx)
    tokens := make([dynamic]Token)
    if "print_lexing" in switches do fmt.println("[Lexing]")
    for t in lex_iterate(&lexCtx) {
        //fmt.printfln("%#v", lexCtx)
        if "print_lexing" in switches do fmt.printfln("%v", t)
        append(&tokens, t)
    }


    if "print_parsing" in switches do fmt.println("[Parsing]")

    tokenIter := tokens[:]
    
    //skip_whitespace_or_newline(&tokenIter)
    //fmt.printfln("%#v", tokenIter)
    for node in parse_iter(&tokenIter) {
        if "print_parsing" in switches do print_node(node^)
        //fmt.printfln("%#v", node^)
    }
    //fmt.printfln("%#v", lexCtx.Intern)
    //fmt.printfln("%#v", sArr)
    return .None
}










InternEntry_format : fmt.User_Formatter : proc(fi : ^fmt.Info, arg : any, verb : rune) -> bool {
    switch &entry in arg {
        case: return false
        case str.Intern_Entry:
            ptr : [^]u8 = &entry.str[0]

            sl := ptr[:entry.len]
            io.write_string(fi.writer, "InternEntry{ len = ")
            fmt.wprint(fi.writer, entry.len)
            io.write_string(fi.writer, ", \"")
            fmt.wprint(fi.writer, transmute(string)sl)
            io.write_string(fi.writer, "\" }")
            return true
    }
}























GIGACHAD :: `
xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx+x+++++++++++++++++;;;;;;;;;;;;
xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx++++++++++++++++;;;;;;;;;;;;;
xxxxxxxxxxxx+xxxxxxxxxxxxX$&&&&&&$$$$$x++++++++;;;;;;;;;;;;;;
xxxxxxxxx++x++xxxxxxxxx&&&&&&&&&$$X$$$&$X++++;;;;;;;;;;;;;;;;
xxxxxxx++x++++++xxxxxx$&&&&&$XXX+xX$X$&&$$$++;;;;;;;;;;;;;;;;
xxxxxx+x+++++++++++xXX;;xXXxxx+;;;;+$&&&$&&X;;;;;;;;;;;;;;;;;
xxxx+++++++++++++++xx:;+XXXXXX+;;;;+x$$$$$&$;;;;;;;;;;;;;;;;;
xxxx+++++++++++++++x :+++XXXX$X+;;::+XX$$&&&+;;;;;;;;;;;;;;;;
xxxx+++++++++++++++; ;+X$&&&&XXxX+;;::X$$$&&x;;;;;;;;;;;;:;:;
xxxx++++++++++++++XX&&$++X&&&&$&$x;;;:+$$Xxx+;;;;;;;:;:;:;::;
xx+x++++++++++++++++&&$+;+$&&&$Xx++;;:;x+::;X;;;;;;;;::::::::
xxx++++++++++++++++++&++::+$$$Xx;;;;;;+$;;+$X;;;;:;::::::::::
xxx++++++++++++++++ +:x;;;;$&&Xxxx;+;+X$+:+++;:;;:::;::::::::
xxx+++++++++++++++; xX+x$&&&$&&$;X$$XXxXX;;;;;;:;::::::::::::
xxx++++++++++++++++;;Xx$$XXXxX&&X$&$$XxXX;:;;;;::::::::::::::
xx+++++++++++++++++++$X:+:+XXX&&X&&&$$X+xx:;;::::::::::::::::
xx++++++++++++++++++$$: xXX$$&&&$&&&$$XxXX:;;::::::::::::::::
xx+++++++++++++++++++XX+$&&&&&&&$&&&&$$$$;:;;::::::::::::::::
x+++++++++++++++++++++$$$&&&&&&$$&&&&&X;:::;;::::::::::::::::
x++++++++++++++++++++;X$&&&&&$X$&&&X+;;;::::;::::::::::::::::
x+++++++++++++++++++++X$&&&&$&&&&X++++;;::::;;:::::::::::::::
++++++++++++++++++++++x$&&&&&&$X++;;+;;;;::::;++;;:::::::::::
++++++++++++++++++++++++;;;  ;XXx+;;;+;::::::;+x++xxxx+;:::::
+++++++++++++++++++++++;;;;   xXx+;+++;::::::;;;xXxXXXxXxXX;:
+++++++++++++++++++++++;;;;   :XXx+xx+;:::::::;+x$$$$$XXXXXXX
+++++++++++++++++++++;;;;;:  ..;XXxXX+;;+;;:::;+xX$$&$$$$XXXX
++++++++++++++++++++++;:..:  .:;x$XXX+;++++++++xXX$$$$$$$$$$$
+++++++++++++++++;++:.::;+x    +$X$xX++X$X$$$XXXXXXXx++++X$&&
++++++++++++++;;;+:  :;;++;     X$X.xXXX+++xXXXXXXXXXxXX$&&XX
++++++++++++;;;:;++;;::;++++X+:.+$;.::+xXXXXXXXXXXXXxXXX$XX++
++++++++;;;;:;;+XXXx:.:::;+++xXX;;:;;xxxXXXXXxxxXXXXXXXXXXxx+
+++++: .::::;;+xXx+;;+++;;+xXXXXX+:++xXXXxx+++xxxXXXXXXXXXXxx
++:   . .:;;++x+;;;;+++x+++xX$$$x::+xxXxxx++++xxxXXXXXXXXXXXX
;      .:;+x++;;;;;++++++++xxX$$;:;+xXXX+++++xxXXXXXXXXXXXXXX
      :;+xx+;;;;++++;+;+++xXX$$&x;++xxx++++++xxXXXXXXXXXXXXXX
   .:;+xXX+;:::;;;+++++xxXXX$$&&$+++++++++xxxXXXXXXXXXXXXXXXX
  :;+xXX$$+. ::;;++++xXXXX$$$$$&;:;++;++++xXXXXXX$$$$$$XXxxxX`