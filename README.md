# TimeMacro.jl

A Julia macro for executing expressions with timeout enforcement, particularly useful when dealing with processes that spawn child processes (C programs, system calls, etc.).

## Overview

`TimeMacro.jl` provides the `@generic_timeout` macro, which allows you to run any Julia expression with:
- **Preprocessing**: Setup code that runs before the main computation
- **Timeout enforcement**: Automatic process termination if execution exceeds a specified time limit
- **Postprocessing**: Cleanup code that runs after the computation completes

This is particularly valuable when working with expressions that spawn child processes (e.g., C executables, system commands), where standard Julia timeout mechanisms may not propagate termination signals to child processes.

## Why This Approach?

When a Julia process spawns child processes (like compiled C programs or system commands), simply timing out the parent Julia process often leaves child processes running. This macro solves this problem by:

1. Running the timed expression in a separate Julia subprocess
2. Monitoring the subprocess with a timer
3. Forcefully killing the subprocess (and its children) if the timeout is exceeded

This ensures complete cleanup even when dealing with complex process trees.

## Installation

```julia
# Add the module to your Julia environment
include("TimeMacro.jl")
using .TimeMacro
```

## Usage

### Basic Syntax

```julia
@generic_timeout preprocess, time_expr, postprocess, timeout_sec 
```

### Arguments

- **`preprocess`**: An expression that returns an array of values to be substituted into `time_expr`
- **`time_expr`**: A string containing the Julia code to execute with timeout enforcement
- **`postprocess`**: An expression that handles cleanup, receives the preprocessed values as argument
- **`timeout_sec`**: Maximum execution time in seconds

### Return Value

Returns a tuple `(result, timed_out)` where:
- `result`: The output of the timed expression (currently `nothing` in this implementation)
- `timed_out`: Boolean flag indicating if the timeout was triggered

## Example

Here's a practical example that demonstrates preprocessing, timing, and postprocessing:

```julia
using TimeMacro

# Example: Running a computation with dynamic parameters
result, timed_out = @generic_timeout(
    # Preprocessing: generate parameters
    () -> begin
        n = 1000000
        iterations = 100
        return [n, iterations]
    end,
    
    # Expression to time (with placeholders)
    """
    # Compute something expensive
    n = #θϵθ#
    iterations = #θϵθ#
    
    result = 0.0
    for i in 1:iterations
        result += sum(rand(n))
    end
    
    println("Computation complete: ", result)
    """,
    
    # Postprocessing: cleanup
    (params) -> begin
        println("Finished with parameters: ", params)
    end,
    
    # Timeout: 5 seconds
    5.0
)

if timed_out
    println("⚠️  Computation exceeded timeout!")
else
    println("✓ Computation completed successfully")
end
```

### Example with Process Spawning

This is where the macro truly shines - handling processes that spawn children:

```julia
# Example: Running a C program that might spawn child processes
result, timed_out = @generic_timeout(
    # Setup: prepare input file
    () -> begin
        input_file = tempname()
        write(input_file, "input data")
        return [input_file]
    end,
    
    # Run external C program
    """
    input_file = "#θϵθ#"
    run(`./my_c_program $input_file`)
    """,
    
    # Cleanup: remove temporary file
    (params) -> begin
        rm(params[1], force=true)
    end,
    
    10.0  # 10 second timeout
)
```

## How It Works

1. **Preprocessing**: The `preprocess` expression executes and returns an array of values
2. **Parameter Substitution**: Each `#θϵθ#` placeholder in `time_expr` is replaced with consecutive values from the preprocessing array
3. **Subprocess Execution**: The modified `time_expr` is executed in a separate Julia process
4. **Timeout Monitoring**: A timer monitors the subprocess and kills it (including children) if timeout is exceeded
5. **Postprocessing**: After completion or timeout, the `postprocess` expression handles cleanup

## Important Notes

- The `time_expr` must be a **string** containing valid Julia code
- Use `#θϵθ#` as placeholders for values from preprocessing (they're replaced sequentially)
- The subprocess is killed with `SIGTERM` first, then `SIGKILL` if necessary
- This approach ensures child processes are terminated, unlike standard Julia timeout mechanisms

## Contributors

- **perro2110**
- **KingllamaTheIII**

## License

[Add your license here]

## Future Improvements

- Capture and return subprocess output
- Support for different signal escalation strategies
- Configurable placeholder patterns
- Better error handling and reporting