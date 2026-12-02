#!/usr/bin/env polaris

# The optimal way to arrange the instructions always puts all uses of the same instruction in a row.
# This way, every repeated instruction always contributes exactly 6 to the total distance.
#
# But which character they are doesn't actually matter since they contribute 6 either way and
# they don't change the starting point for the next instruction.
# So assuming that all instructions appear at least once, the total distance of these is just
# (number of repeated instructions)*6 = (number of total instructions - 5)*6
# (- 5 because the first red instruction is also an implicitly repeated instruction)
#
# The the optimal way to arrange the transitional instructions is always in reverse sorted order
# vbgyo such that each instruction contributes 5. So these contribute exactly 25, giving
# a total distnace of 25 + (#instructions - 5)*6
print(25 + (parseInt(!cat "../input.txt" | wc "-c") - 5)*6)
