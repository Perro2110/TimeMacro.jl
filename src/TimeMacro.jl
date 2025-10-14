module TimeMacro


# empty function
nothing_func() = nothing

"""
    @generic_timeout preprocess, process, postprocess, timeout_sec
Generic macro to run an expression with preprocessing and postprocessing steps, enforcing a timeout.
# Arguments
- `process`: String expression to time (e.g., the main computation)
- `preprocess`: Expression to run before timing (e.g., setup)
- `postprocess`: Expression to run after timing (e.g., cleanup)
- `timeout_sec`: Timeout in seconds
# Returns
- `Tuple{Any, Bool}`: (result, timed_out) where result is the output of `process` and timed_out is a boolean flag
# Description
This macro allows for flexible execution of any expression with defined preprocessing and postprocessing steps,
while enforcing a timeout. It captures any errors and indicates if a timeout occurred.
"""
macro generic_timeout(
    process,
    timeout_sec,
    preprocess = nothing_func,
    postprocess = nothing_func
    )
    return quote
        # check if process and postprocess are functions
        @assert $(esc(process)) isa String "process must be String"

        local process_str = $(esc(process))
        local preprocess_fn = $(esc(preprocess))
        local postprocess_fn = $(esc(postprocess))
        local timeout = $(esc(timeout_sec))

        local result = nothing
        local timed_out = false

        try
            # preprocess step
            Metakwargs = preprocess_fn()

            # replace in process any occurrence of #=(^ϵ^)=# with Metakwargs[i] variable
            process_str = foldl(
                (s, v) -> replace(s, "#=(^ϵ^)=#" => string(v), count = 1),
                Metakwargs;
                init = process_str,
            )

            # start the subprocess
            local proc = run(`julia -e $process_str`, wait = false)

            # create timeout timer
            local timer = Timer(timeout) do t
                if process_running(proc)
                    @warn "Process exceeded timeout of $timeout seconds, killing..."
                    kill(proc, Base.SIGTERM)
                    sleep(0.5)
                    process_running(proc) && kill(proc, Base.SIGKILL)
                    timed_out = true
                end
            end

            # wait for process to complete
            wait(proc)
            close(timer)

            # check if process was successful
            if proc.exitcode != 0 && !timed_out
                @warn "Process exited with code $(proc.exitcode)"
                timed_out = true
            end

            # postprocess step only if not timed out
            if !timed_out
                result = postprocess_fn(Metakwargs)
            end

        catch e
            @warn "Error in @generic_timeout: $e"
            if !timed_out
                timed_out = occursin("timeout", lowercase(string(e)))
            end
            result = nothing
            timed_out = true
        end
        (result, timed_out)
    end
end


export @generic_timeout

end
