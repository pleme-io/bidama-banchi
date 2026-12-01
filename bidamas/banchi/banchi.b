@moduledoc """
banchi (番地) — IPv4 addresses and prefixes as values: read a dotted quad or a CIDR, ask whether one prefix holds another, carve subnets and number hosts as Terraform's `cidrsubnet` and `cidrhost` do, and refuse prefixes that overlap, each refusal scoped to its entry while its siblings stand.

    carve("10.70.0.0/16", [{name: "a", newbits: 8, netnum: 1}])[:subnets] #=> [{name: "a", cidr: "10.70.1.0/24"}]
"""

use("kyohi", %i[ok ok? refusal refusal_of refused value])
use("ran", %i[stream_seed take_ints])
use("retsu", %i[find_first first is_empty last push size])

@doc """
digits?: Whether text is one or more decimal digits and nothing else.

    digits?("024") #=> true
    digits?("-1") #=> false
"""
def digits?(text)
  not is_empty(text) and
    is_empty(filter((c) -> not blue::contains?("0123456789", c), chars(text)))
end

@doc """
octet?: Whether text is one octet of a dotted quad: decimal digits worth 0 to 255.

    [octet?("255"), octet?("256"), octet?("")] #=> [true, false, false]
"""
def octet?(text)
  digits?(text) and to_int(text) <= 255
end

@doc """
octets?: Whether every part of a split dotted quad is an octet.

    [octets?(["10", "0", "0", "1"]), octets?(["10", "x"])] #=> [true, false]
"""
def octets?(parts)
  not any?((p) -> not octet?(p), parts)
end

@doc """
address?: Whether a value is a dotted IPv4 address: text of four octets.

    [address?("192.168.50.7"), address?("192.168.500.7"), address?(nil)] #=> [true, false, false]
"""
def address?(text)
  if string?(text)
    ps = split(text, ".")
    size(ps) == 4 and octets?(ps)
  else
    false
  end
end

@doc """
address: A dotted IPv4 address as one integer, or nil when the text is not one.

    address("192.168.50.1") #=> 3232248321
"""
def address(text)
  if address?(text)
    reduce((acc, o) -> acc * 256 + to_int(o), 0, split(text, "."))
  end
end

@doc """
dotted: An integer as a dotted IPv4 address.

    dotted(3232248321) #=> "192.168.50.1"
"""
def dotted(n)
  join(
    map((s) -> to_s(bit_and(shift_right_logical(n, s), 255)), [24, 16, 8, 0]),
    "."
  )
end

@doc """
span: How many addresses a prefix length covers.

    [span(24), span(32), span(0)] #=> [256, 1, 4_294_967_296]
"""
def span(prefix)
  shift_left(1, 32 - prefix)
end

@doc """
floor_to: The first address of the length-`prefix` block that holds the integer address `n`.

    dotted(floor_to(address("10.70.3.9"), 16)) #=> "10.70.0.0"
"""
def floor_to(n, prefix)
  shift_left(shift_right_logical(n, 32 - prefix), 32 - prefix)
end

@doc """
parse: `a.b.c.d/n` as its network and prefix length, the host bits cleared, or nil when it is not one.

    parse("192.168.50.7/24") #=> {network: 3232248320, prefix: 24}
    parse("192.168.50.0/33") #=> nil
"""
def parse(text)
  ps = if string?(text)
    split(text, "/")
  else
    []
  end
  p = if size(ps) == 2 and digits?(last(ps))
    to_int(last(ps))
  end
  if p.nil? or p > 32 or not address?(first(ps))
    nil
  else
    {network: floor_to(address(first(ps)), p), prefix: p}
  end
end

@doc """
net: A prefix from CIDR text, a bare address (its /32) or a `{network, prefix}` record, the host bits cleared; nil when it is none of these.

    net("10.0.0.9") #=> {network: 167772169, prefix: 32}
"""
def net(x)
  if map?(x) and integer?(x[:network]) and integer?(x[:prefix])
    if x[:prefix] >= 0 and
        x[:prefix] <= 32 and
        x[:network] >= 0 and
        x[:network] < span(0)
      {network: floor_to(x[:network], x[:prefix]), prefix: x[:prefix]}
    end
  elsif address?(x)
    {network: address(x), prefix: 32}
  else
    parse(x)
  end
end

@doc """
must: `net` of x, or a `:bad_option` raise naming x when it is no prefix.

    must("10.0.0.0/8")[:prefix] #=> 8
"""
def must(x)
  n = net(x)
  if n.nil?
    raise(:bad_option, "banchi: #{to_s(x)} is not an IPv4 address or prefix")
  end
  n
end

@doc """
cidr: A prefix as its canonical CIDR text, the host bits cleared.

    cidr("10.70.3.9/16") #=> "10.70.0.0/16"
"""
def cidr(x)
  n = must(x)
  "#{dotted(n[:network])}/#{n[:prefix]}"
end

@doc """
contains?: Whether the prefix `outer` holds `inner`, an address or a prefix.

    contains?("10.70.0.0/16", "10.70.255.1") #=> true
    contains?("10.70.0.0/16", "10.0.0.0/8") #=> false
"""
def contains?(outer, inner)
  o = must(outer)
  i = must(inner)
  i[:prefix] >= o[:prefix] and floor_to(i[:network], o[:prefix]) == o[:network]
end

@doc """
inside?: Whether the address or prefix `x` lies in the prefix `outer`; `contains?` with its arguments the other way round.

    inside?("192.168.60.9", "192.168.60.0/24") #=> true
"""
def inside?(x, outer)
  contains?(outer, x)
end

@doc """
overlaps?: Whether two prefixes share an address; one then holds the other.

    overlaps?("10.0.0.0/16", "10.0.3.0/24") #=> true
"""
def overlaps?(a, b)
  contains?(a, b) or contains?(b, a)
end

@doc """
fits?: Whether the prefix record `n` can take `newbits` more bits and number `netnum` among the subnets that makes.

    fits?(net("10.0.0.0/30"), 2, 3) #=> true
"""
def fits?(n, newbits, netnum)
  integer?(newbits) and
    integer?(netnum) and
    newbits >= 0 and
    n[:prefix] + newbits <= 32 and
    netnum >= 0 and
    netnum < shift_left(1, newbits)
end

@doc """
no_room: Why the prefix record `n` has no subnet `netnum` at `newbits` more bits.

    no_room(net("10.0.0.0/30"), 3, 0) #=> "10.0.0.0/30 has no subnet 0 at 3 more bits"
"""
def no_room(n, newbits, netnum)
  "#{cidr(n)} has no subnet #{to_s(netnum)} at #{to_s(newbits)} more bits"
end

@doc """
subnet: Subnet `netnum` of the prefix extended by `newbits`, as Terraform's `cidrsubnet` gives it; a `:bad_option` raise when it does not fit.

    subnet("10.70.0.0/16", 8, 1) #=> "10.70.1.0/24"
"""
def subnet(prefix, newbits, netnum)
  n = must(prefix)
  if not fits?(n, newbits, netnum)
    raise(:bad_option, "banchi: #{no_room(n, newbits, netnum)}")
  end
  p = n[:prefix] + newbits
  cidr({network: n[:network] + netnum * span(p), prefix: p})
end

@doc """
host: Address `hostnum` of the prefix, counted back from its end when negative, as Terraform's `cidrhost` gives it; a `:bad_option` raise past either end.

    [host("10.12.112.0/20", 16), host("10.12.112.0/20", -1)] #=> ["10.12.112.16", "10.12.127.255"]
"""
def host(prefix, hostnum)
  n = must(prefix)
  s = span(n[:prefix])
  if not integer?(hostnum) or hostnum >= s or hostnum < -s
    raise(:bad_option, "banchi: #{cidr(n)} has no host #{to_s(hostnum)}")
  end
  dotted(n[:network] + hostnum % s)
end

@doc """
hosts: How many host addresses a prefix offers: all but its network and broadcast addresses, both of a /31 (RFC 3021) and the one of a /32.

    [hosts("10.0.0.0/24"), hosts("10.0.0.0/31"), hosts("10.0.0.1/32")] #=> [254, 2, 1]
"""
def hosts(prefix)
  p = must(prefix)[:prefix]
  if p >= 31
    span(p)
  else
    span(p) - 2
  end
end

@doc """
claim: Entries `{name, …}` claiming prefixes in order: `place(e)` answers a kyohi result holding the CIDR text; the first claim of a range stands, and a later one overlapping it or failing to place is refused alone.

    claim([{name: "a"}], (_e) -> ok("10.0.0.0/8"))[:standing] #=> [{name: "a", cidr: "10.0.0.0/8"}]
"""
def claim(entries, place)
  reduce(
    fn(acc, e)
      got = place(e)
      if not ok?(got)
        assoc(acc, :refusals, push(acc[:refusals], refusal_of(got)))
      else
        c = value(got)
        clash = find_first((s) -> overlaps?(s[:cidr], c), acc[:standing])
        if clash.nil?
          assoc(acc, :standing, push(acc[:standing], {name: e[:name], cidr: c}))
        else
          assoc(
            acc,
            :refusals,
            push(
              acc[:refusals],
              refusal(
                :overlap,
                "#{to_s(e[:name])}: #{c} overlaps #{to_s(clash[:name])} #{clash[:cidr]}"
              )
            )
          )
        end
      end
    end,
    {standing: [], refusals: []},
    entries
  )
end

@doc """
overlaps: The refusals of named prefixes `{name, cidr}` that overlap an earlier one or are no prefix; empty when they are disjoint.

    overlaps([{name: "a", cidr: "10.0.0.0/16"}, {name: "b", cidr: "10.1.0.0/16"}]) #=> []
"""
def overlaps(entries)
  get(
    claim(
      entries,
      fn(e)
        n = net(e[:cidr])
        if n.nil?
          refused(
            refusal(
              :not_cidr,
              "#{to_s(e[:name])}: #{to_s(e[:cidr])} is not an IPv4 prefix"
            )
          )
        else
          ok(cidr(n))
        end
      end
    ),
    :refusals
  )
end

@doc """
carve: Subnets `{name, newbits, netnum}` cut from `base` as `subnet` cuts them: `{subnets, refusals}`, where a plan entry that does not fit, or overlaps an earlier subnet, is refused alone and the rest stand.

    carve("10.70.0.0/16", [{name: "a", newbits: 8, netnum: 0}, {name: "b", newbits: 4, netnum: 0}])[:subnets] #=> [{name: "a", cidr: "10.70.0.0/24"}]
"""
def carve(base, plan)
  b = net(base)
  if b.nil?
    {
      subnets: [],
      refusals: [refusal(:not_cidr, "#{to_s(base)} is not an IPv4 prefix")]
    }
  else
    got = claim(
      plan,
      fn(e)
        if fits?(b, e[:newbits], e[:netnum])
          ok(subnet(b, e[:newbits], e[:netnum]))
        else
          refused(
            refusal(
              :no_room,
              "#{to_s(e[:name])}: #{no_room(b, e[:newbits], e[:netnum])}"
            )
          )
        end
      end
    )
    {subnets: got[:standing], refusals: got[:refusals]}
  end
end

@doc """
law_cases: `n` seeded cases for the laws: an address, a prefix length, extra bits and a subnet number, each from its own stream of `seed`.

    size(law_cases(1, 3)) #=> 3
"""
def law_cases(seed, n)
  as = take_ints(stream_seed(seed, 0), span(0), n)
  ps = take_ints(stream_seed(seed, 1), 33, n)
  ks = take_ints(stream_seed(seed, 2), 9, n)
  is = take_ints(stream_seed(seed, 3), 256, n)
  map((i) -> {a: as[i], p: ps[i], k: ks[i], i: is[i]}, range(0, n))
end

test "the empty case and the edges: nothing to check or carve, /0 holds every address, /32 holds one"
  assert overlaps([]) == []
  assert carve("10.0.0.0/16", []) == {subnets: [], refusals: []}
  assert parse("0.0.0.0/0") == {network: 0, prefix: 0}
  assert contains?("0.0.0.0/0", "255.255.255.255") == true
  assert contains?("0.0.0.0/0", "0.0.0.0") == true
  assert hosts("0.0.0.0/0") == 4_294_967_294
  assert span(0) == 4_294_967_296
  assert span(32) == 1
  assert hosts("10.0.0.1/32") == 1
  assert contains?("10.0.0.1/32", "10.0.0.1") == true
  assert contains?("10.0.0.1/32", "10.0.0.2") == false
  assert subnet("10.0.0.1/32", 0, 0) == "10.0.0.1/32"
  assert host("10.0.0.1/32", 0) == "10.0.0.1"
  assert dotted(0) == "0.0.0.0"
  assert dotted(span(0) - 1) == "255.255.255.255"
end

test "identity: subnet(p, 0, 0) is p, cidr is canonical, and text round-trips through integers"
  assert subnet("10.70.0.0/16", 0, 0) == "10.70.0.0/16"
  assert cidr("10.70.3.9/16") == "10.70.0.0/16"
  assert cidr(net("10.70.0.0/16")) == "10.70.0.0/16"
  assert dotted(address("10.20.30.40")) == "10.20.30.40"
  assert address(dotted(3_232_248_321)) == 3_232_248_321
  assert net({network: address("10.70.3.9"), prefix: 16}) ==
    parse("10.70.0.0/16")
end

test "independent values: Terraform's cidrsubnet and cidrhost examples"
  assert subnet("10.70.0.0/16", 8, 1) == "10.70.1.0/24"
  assert subnet("172.16.0.0/12", 4, 2) == "172.18.0.0/16"
  assert subnet("10.1.2.0/24", 4, 15) == "10.1.2.240/28"
  assert host("10.12.112.0/20", 16) == "10.12.112.16"
  assert host("10.12.112.0/20", 268) == "10.12.113.12"
  assert host("10.12.112.0/20", -1) == "10.12.127.255"
  assert address("192.168.50.1") == 3_232_248_321
  assert hosts("10.0.0.0/24") == 254
  assert hosts("10.0.0.0/31") == 2
  assert overlaps?("10.0.0.0/16", "10.0.3.0/24") == true
  assert overlaps?("10.0.0.0/24", "10.0.1.0/24") == false
  assert contains?("10.70.0.0/16", "10.0.0.0/8") == false
  assert contains?("10.0.0.0/24", "10.0.0.0/8") == false
  assert inside?("10.0.0.0/24", "10.0.0.0/8") == true
  assert inside?("10.0.0.0/8", "10.0.0.0/24") == false
  assert octets?([]) == true
  assert octets?(%w[1 256]) == false
end

test "control: overlapping subnets are refused, each alone, and their siblings stand"
  got = carve(
    "10.70.0.0/16",
    [
      {name: "public", newbits: 8, netnum: 0},
      {name: "wide", newbits: 4, netnum: 0},
      {name: "private", newbits: 8, netnum: 16},
      {name: "far", newbits: 8, netnum: 256},
      {name: "bits", newbits: 17, netnum: 0}
    ]
  )
  assert got[:subnets] ==
    [
      {name: "public", cidr: "10.70.0.0/24"},
      {name: "private", cidr: "10.70.16.0/24"}
    ]
  assert map((r) -> r[0], got[:refusals]) == %i[overlap no_room no_room]
  assert got[:refusals][0][1] ==
    "wide: 10.70.0.0/20 overlaps public 10.70.0.0/24"
  assert overlaps(
    [
      {name: "a", cidr: "10.0.0.0/16"},
      {name: "b", cidr: "10.0.3.0/24"},
      {name: "c", cidr: "10.1.0.0/16"},
      {name: "d", cidr: "nope"}
    ]
  ) ==
    [
      refusal(:overlap, "b: 10.0.3.0/24 overlaps a 10.0.0.0/16"),
      refusal(:not_cidr, "d: nope is not an IPv4 prefix")
    ]
  assert carve("ten", [{name: "a", newbits: 1, netnum: 0}]) ==
    {subnets: [], refusals: [refusal(:not_cidr, "ten is not an IPv4 prefix")]}
end

test "malformed text is nil to parse and a :bad_option raise to the arithmetic"
  assert parse("192.168.50.0").nil?
  assert parse("192.168.50.0/33").nil?
  assert parse("192.168.50.0/-1").nil?
  assert parse("192.168.500.0/24").nil?
  assert parse("10.0.0.0/x").nil?
  assert parse("10.0.0.0/").nil?
  assert parse(nil).nil?
  assert address("1.2.3").nil?
  assert address("1.2.3.4.5").nil?
  assert address("1..3.4").nil?
  assert net({network: -1, prefix: 8}).nil?
  assert net({network: 0, prefix: 33}).nil?
  assert digits?("") == false
  assert octet?("256") == false
  assert address?(nil) == false
  assert must("10.0.0.0/8") == {network: 167_772_160, prefix: 8}
  assert kyohi::raised(() -> must("x")) == :bad_option
  assert kyohi::raised(() -> subnet("10.0.0.0/30", 3, 0)) == :bad_option
  assert kyohi::raised(() -> subnet("10.0.0.0/24", 2, 4)) == :bad_option
  assert kyohi::raised(() -> subnet("10.0.0.0/24", -1, 0)) == :bad_option
  assert kyohi::raised(() -> host("10.0.0.0/30", 4)) == :bad_option
  assert kyohi::raised(() -> host("10.0.0.0/30", -5)) == :bad_option
  assert host("10.0.0.0/30", -4) == "10.0.0.0"
  assert fits?(net("10.0.0.0/30"), 2, 3) == true
  assert fits?(net("10.0.0.0/30"), 3, 0) == false
  assert floor_to(address("10.70.3.9"), 16) == address("10.70.0.0")
  assert claim([], (e) -> ok(e)) == {standing: [], refusals: []}
end

test "laws over seeded addresses and prefixes: round trips, a prefix holds its subnets, sibling subnets are disjoint and adjacent"
  broken = filter(
    fn(c)
      text = "#{dotted(c[:a])}/#{c[:p]}"
      base = cidr(text)
      k = if c[:p] + c[:k] > 32
        32 - c[:p]
      else
        c[:k]
      end
      cap = shift_left(1, k)
      i = c[:i] % cap
      s = subnet(base, k, i)
      nxt = if i + 1 < cap
        subnet(base, k, i + 1)
      end
      not (
        address(dotted(c[:a])) == c[:a] and
        contains?(text, dotted(c[:a])) and
        subnet(base, 0, 0) == base and
        parse(base) == parse(text) and
        contains?(base, s) and
        must(s)[:prefix] == c[:p] + k and
        (
          nxt.nil? or
          not overlaps?(s, nxt) and
            must(nxt)[:network] == must(s)[:network] + span(c[:p] + k)
        ) and
        host(base, 0) == dotted(must(base)[:network]) and
        host(base, -1) == dotted(must(base)[:network] + span(c[:p]) - 1)
      )
    end,
    law_cases(20_261_201, 300)
  )
  assert broken == []
  assert size(law_cases(1, 300)) == 300
end
