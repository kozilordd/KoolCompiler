package ReplHarness

import "core:fmt"
import str "core:strings"
import "core:os"
import win "core:sys/windows"
import kool "./Compiler"
import dn "core:dynlib"
import "core:time"
import libc "core:c/libc"

main :: proc()
{
    //jmp_buffer := libc.jmp_buf{}
    compilerLib : dn.Library
    lastUpdate := time.Time{}
    update_compiler(&compilerLib, &lastUpdate)

    switches := make(kool.ReplSwitches)
    run := true
    for run
    {
        //libc.setjmp(&jmp_buffer)
        switch repl(&switches)
        {
            case .Quit: run = false
            case .Recompile:
            {
                update_compiler(&compilerLib, &lastUpdate)
            }
            case .None:
        }
        free_all(context.temp_allocator)
    }
}

update_compiler :: proc(compilerLib : ^dn.Library, lastCompilerUpdate : ^time.Time)
{
    fmt.println("\\\\Compiling the compiler...")
    
    //Compile compiler
    when ODIN_DEBUG {
        libc.system("odin build ./Compiler -build-mode:dll -out:./Compiler.dll -debug")
    }
    else {
        libc.system("odin build ./Compiler -build-mode:dll -out:./Compiler.dll")
    }


    fileInfo, statErr := os.stat("./Compiler.dll", context.allocator)
    defer os.file_info_delete(fileInfo, context.allocator)

    dllModTime := fileInfo.modification_time
    
    fmt.println("\\\\Reloading the compiler...")

    dn.unload_library(compilerLib^)

    dir, err := os.get_working_directory(context.temp_allocator)


    fileDir := str.concatenate({dir, "/Compiler.dll"}, context.temp_allocator)
    newDir := str.concatenate({dir, "/Compiler_tmp.dll"}, context.temp_allocator)
    win.CopyFileExW(win.utf8_to_wstring(fileDir),
                    win.utf8_to_wstring(newDir), nil, nil, nil, 0)

    lib, libLoaded := dn.load_library("./Compiler_tmp.dll")
    if !libLoaded do panic("Could not load the compiler, exiting...")

    symbol, symbolFound := dn.symbol_address(lib, "repl")
    if !symbolFound do panic("Could not load the repl function, exiting...")
        
    compilerLib^ = lib
    lastCompilerUpdate^ = dllModTime
    repl = auto_cast symbol
    return
}

repl : kool.ReplSignature
