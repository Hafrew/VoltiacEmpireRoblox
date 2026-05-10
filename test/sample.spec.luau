-- selene: allow(undefined_variable)

return function()
	describe("tooling", function()
		it("runs TestEZ", function()
			expect(true).to.equal(true)
		end)
	end)
end
