using Test
using TimeMacro

@testset "TimeMacro.@generic_timeout Tests" begin

    # ===== Helper Functions for Testing =====

    # Preprocess that returns empty array
    function empty_preprocess()
        return String[]
    end

    # Preprocess that returns parameters to substitute
    function params_preprocess()
        return ["10", "20", "30"]
    end

    # Preprocess that prepares temporary files
    function file_preprocess()
        tmpfile = tempname()
        open(tmpfile, "w") do f
            write(f, "test data")
        end
        return [tmpfile]
    end

    # Empty postprocess
    function empty_postprocess(meta)
        nothing
    end

    # Postprocess that cleans up files
    function cleanup_postprocess(meta)
        for file in meta
            isfile(file) && rm(file)
        end
    end

    # Postprocess that verifies results
    global postprocess_called = false
    function verify_postprocess(meta)
        global postprocess_called = true
    end

    @testset "Basic functionality" begin
        @testset "Simple execution without parameters" begin
            result, timed_out = @generic_timeout(
                "println(\"Hello World\")",
                5.0,
                empty_preprocess,
                empty_postprocess
            )
            @test timed_out == false
            @test result === nothing  # The macro always returns nothing for result
        end

        @testset "Execution with timeout" begin
            result, timed_out =
                @generic_timeout("sleep(10)", 1.0, empty_preprocess, empty_postprocess)
            @test timed_out == true
            @test result === nothing
        end

        @testset "Quick computation completes" begin
            result, timed_out = @generic_timeout(
                "x = 1 + 1; println(x)",
                2.0,
                empty_preprocess,
                empty_postprocess
            )
            @test timed_out == false
        end
    end

    @testset "Parameter substitution with #=(^ϵ^)=#" begin
        @testset "Single parameter substitution" begin
            function single_param_preprocess()
                return ["42"]
            end

            result, timed_out = @generic_timeout(
                "x = #=(^ϵ^)=#; println(x * 2)",
                2.0,
                single_param_preprocess,
                empty_postprocess
            )
            @test timed_out == false
        end

        @testset "Multiple parameters substitution" begin
            function multi_param_preprocess()
                return ["10", "20", "30"]
            end

            result, timed_out = @generic_timeout(
                "a = #=(^ϵ^)=#; b = #=(^ϵ^)=#; c = #=(^ϵ^)=#; println(a + b + c)",
                2.0,
                multi_param_preprocess,
                empty_postprocess
            )
            @test timed_out == false
        end

        @testset "String parameter substitution" begin
            function string_param_preprocess()
                return ["\"Hello\"", "\"World\""]
            end

            result, timed_out = @generic_timeout(
                "s1 = #=(^ϵ^)=#; s2 = #=(^ϵ^)=#; println(s1 * \" \" * s2)",
                2.0,
                string_param_preprocess,
                empty_postprocess
            )
            @test timed_out == false
        end

        @testset "Complex expression substitution" begin
            function complex_param_preprocess()
                return ["[1,2,3]", "sum", "10"]
            end

            result, timed_out = @generic_timeout(
                "arr = #=(^ϵ^)=#; op = #=(^ϵ^)=#; val = #=(^ϵ^)=#; println(op(arr) + val)",
                2.0,
                complex_param_preprocess,
                empty_postprocess
            )
            @test timed_out == false
        end
    end

    @testset "Preprocess and Postprocess integration" begin
        @testset "Postprocess is called after successful execution" begin
            global postprocess_called = false

            result, timed_out =
                @generic_timeout("x = 1", 2.0, empty_preprocess, verify_postprocess)

            @test timed_out == false
            @test postprocess_called == true
        end

        @testset "File cleanup in postprocess" begin
            function create_temp_preprocess()
                tmpfile = tempname()
                open(tmpfile, "w") do f
                    write(f, "temporary data")
                end
                return [tmpfile]
            end

            function cleanup_files_postprocess(meta)
                for file in meta
                    isfile(file) && rm(file)
                end
            end

            result, timed_out = @generic_timeout(
                "println(\"Working with temp files\")",
                2.0,
                create_temp_preprocess,
                cleanup_files_postprocess
            )

            @test timed_out == false
        end

        @testset "Preprocess prepares data for time_expr" begin
            function data_preprocess()
                # Prepare data that will be used in time_expr
                return ["100", "sqrt"]
            end

            result, timed_out = @generic_timeout(
                "val = #=(^ϵ^)=#; op = #=(^ϵ^)=#; println(op(val))",
                2.0,
                data_preprocess,
                empty_postprocess
            )

            @test timed_out == false
        end
    end

    @testset "Error handling" begin
        @testset "Syntax error in time_expr" begin
            result, timed_out = @generic_timeout(
                "this is not valid julia code",
                2.0,
                empty_preprocess,
                empty_postprocess
            )
            # Should handle the error and report timeout
            @test timed_out == true
        end

        @testset "Runtime error in time_expr" begin
            result, timed_out = @generic_timeout(
                "x = loredipsum()",  # Division by zero
                2.0,
                empty_preprocess,
                empty_postprocess
            )
            @test timed_out == true  # Error is caught and reported as timeout
        end

        @testset "Error in preprocess" begin
            function failing_preprocess()
                error("Preprocess failed!")
            end

            result, timed_out = @generic_timeout(
                "println(\"test\")",
                2.0,
                failing_preprocess,
                empty_postprocess
            )
            @test timed_out == true
        end

        @testset "Error in postprocess" begin
            function failing_postprocess(meta)
                error("Postprocess failed!")
            end

            result, timed_out = @generic_timeout(
                "println(\"test\")",
                2.0,
                empty_preprocess,
                failing_postprocess
            )
            @test timed_out == true
        end
    end

    @testset "Timeout behavior" begin
        @testset "Very short timeout" begin
            result, timed_out = @generic_timeout(
                "sleep(0.1)",
                0.01,  # 10ms timeout
                empty_preprocess,
                empty_postprocess
            )
            @test timed_out == true
        end

        @testset "Zero timeout" begin
            result, timed_out =
                @generic_timeout("x = 1", 0.0, empty_preprocess, empty_postprocess)
            @test timed_out == true
        end

        @testset "Large timeout for quick operation" begin
            result, timed_out =
                @generic_timeout("x = 1 + 1", 100.0, empty_preprocess, empty_postprocess)
            @test timed_out == false
        end

        @testset "Process is killed on timeout" begin
            # Verify that the process is actually terminated
            start_time = time()
            result, timed_out = @generic_timeout(
                "while true; sleep(0.1); end",  # Infinite loop
                1.0,
                empty_preprocess,
                empty_postprocess
            )
            elapsed = time() - start_time

            @test timed_out == true
            @test elapsed < 2.0  # Should terminate within ~1.5 seconds
        end
    end

    @testset "Complex scenarios" begin
        @testset "Multi-line Julia code" begin
            julia_code = """
            function factorial(n)
                n <= 1 ? 1 : n * factorial(n-1)
            end
            result = factorial(5)
            println(result)
            """

            result, timed_out =
                @generic_timeout(julia_code, 3.0, empty_preprocess, empty_postprocess)
            @test timed_out == false
        end

        @testset "Code with package imports" begin
            # Test with code that uses standard packages
            code = """
            using Statistics
            data = [1, 2, 3, 4, 5]
            println(mean(data))
            """

            result, timed_out =
                @generic_timeout(code, 5.0, empty_preprocess, empty_postprocess)
            @test timed_out == false
        end

        @testset "Parameter substitution in complex code" begin
            function setup_preprocess()
                return ["10", "20", "[1,2,3,4,5]"]
            end

            complex_code = """
            a = #=(^ϵ^)=#
            b = #=(^ϵ^)=#
            data = #=(^ϵ^)=#
            result = a + b + sum(data)
            println(result)
            """

            result, timed_out =
                @generic_timeout(complex_code, 3.0, setup_preprocess, empty_postprocess)
            @test timed_out == false
        end

        @testset "Nested substitutions" begin
            function nested_params()
                return ["Dict(:a => 1, :b => 2)", "[:a, :b]"]
            end

            code = """
            d = #=(^ϵ^)=#
            keys_to_check = #=(^ϵ^)=#
            for k in keys_to_check
                println(d[k])
            end
            """

            result, timed_out =
                @generic_timeout(code, 2.0, nested_params, empty_postprocess)
            @test timed_out == false
        end
    end

    @testset "Edge cases" begin
        @testset "Empty time_expr" begin
            result, timed_out =
                @generic_timeout("", 1.0, empty_preprocess, empty_postprocess)
            # Empty code should complete successfully
            @test timed_out == false
        end

        @testset "No parameter placeholders" begin
            function unused_params()
                return ["unused1", "unused2"]
            end

            result, timed_out = @generic_timeout(
                "println(\"No placeholders here\")",
                2.0,
                unused_params,
                empty_postprocess
            )
            @test timed_out == false
        end

        @testset "More placeholders than parameters" begin
            function insufficient_params()
                return ["only_one"]
            end

            result, timed_out = @generic_timeout(
                "a = #=(^ϵ^)=#; b = #=(^ϵ^)=#",  # Two placeholders, only one parameter
                2.0,
                insufficient_params,
                empty_postprocess
            )
            # This should cause an error
            @test timed_out == true
        end

        @testset "Special characters in parameters" begin
            function special_chars_params()
                return ["\"Hello\\nWorld\"", "\"Tab\\there\""]
            end

            result, timed_out = @generic_timeout(
                "s1 = #=(^ϵ^)=#; s2 = #=(^ϵ^)=#; println(s1); println(s2)",
                2.0,
                special_chars_params,
                empty_postprocess
            )
            @test timed_out == false
        end
    end

    @testset "Performance scenarios" begin
        @testset "CPU intensive task with timeout" begin
            cpu_code = """
            function intensive_calc(n)
                sum = 0.0
                for i in 1:n
                    for j in 1:n
                        sum += sqrt(i*j)
                    end
                end
                return sum
            end
            intensive_calc(1000)
            """

            result, timed_out =
                @generic_timeout(cpu_code, 3.0, empty_preprocess, empty_postprocess)
            # Should complete within timeout
            @test timed_out == false
        end

        @testset "Memory intensive task" begin
            mem_code = """
            # Allocate a large but not excessive array
            data = zeros(1000, 1000)
            println(sum(data))
            """

            result, timed_out =
                @generic_timeout(mem_code, 5.0, empty_preprocess, empty_postprocess)
            @test timed_out == false
        end
    end
end
