function gpp --wraps='g++ -std=c++23 -Wall -Wextra -fcoroutines' --description 'g++ with default flags'
    command g++ -std=c++23 -Wall -Wextra -fcoroutines $argv
end
